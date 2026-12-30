//! A remoteAXService session: the handshake Xcode 27's Device Hub does, the trees the phone pushes after every
//! change, and requests (one at a time).
//!
//! The handshake matters: the phone asks the host `hostAPIVersion` and wants every message acknowledged. A host
//! that doesn't answer still gets a first tree but no more pushes once WebDriverAgent isn't running (our rounds 1
//! and 2, `docs/dev/ios27-native.md`). Answering as Xcode does (7), acknowledging, and waiting for
//! `deviceAPIVersion` before `clientNeedsAccessibility:` keeps it answering without WDA (round 3).

use std::collections::{HashMap, HashSet, VecDeque};
#[cfg(feature = "debug-cmds")]
use std::sync::Weak;
#[cfg(test)]
use std::sync::atomic::AtomicUsize;
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use plist::Value;
use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt, BufReader, ReadHalf, WriteHalf};
use tokio::sync::{mpsc, watch};

use crate::archive::{self, Obj, ObjectRef, Param};
use crate::dtx::{self, Frame};
#[cfg(feature = "debug-cmds")]
use crate::tree::Pushed;
use crate::tree::{self, Element, attr};
use crate::{AxError, Result};

/// What Xcode 27's AXAuditRemoteDevice answers when the phone asks `hostAPIVersion`
const HOST_API_VERSION: u64 = 7;
/// The cached-tree client type Xcode uses
const CLIENT_TYPE: i64 = 2;
/// Default per-request reply timeout: idle reads take 5–60 ms over USB, while a busy foreground app (such as a
/// Debug build during cold launch) can stall main-thread AX IPC for 2–4 s. Overridable per session via
/// [`Session::with_request_timeout`] (`IPHONE_CONTROL_AX_TIMEOUT_MS`).
pub const REQUEST_TIMEOUT: Duration = Duration::from_secs(4);

/// A single keyboard key's labels read by [`Session::keyboard_keys_within`]
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct KeyboardKey {
    pub label: String,
    pub user_input_labels: Vec<String>,
}

/// The on-screen keyboard's `space` and return/submit keys, read from the tail of the frontmost app's children
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct KeyboardKeys {
    pub space: Option<KeyboardKey>,
    pub submit: Option<KeyboardKey>,
}

/// How many trailing children of the app (or a keyboard container) [`Session::keyboard_keys_within`] inspects
const KEYBOARD_TAIL: usize = 16;

fn is_return_key_id(id: &str) -> bool {
    matches!(
        id,
        "Search"
            | "Return"
            | "Go"
            | "Send"
            | "Done"
            | "Next"
            | "Join"
            | "Route"
            | "Continue"
            | "Google"
            | "Yahoo"
            | "EmergencyCall"
    )
}

fn extract_keyboard_keys(els: &[Element]) -> KeyboardKeys {
    let Some(space_idx) = els.iter().position(|e| crate::node::kind(e) == "Key" && e.identifier == "space") else {
        return KeyboardKeys::default();
    };
    let space = KeyboardKey {
        label: els[space_idx].label.clone(),
        user_input_labels: els[space_idx].user_input_labels.clone(),
    };
    let after = &els[space_idx + 1..];
    let submit_el =
        after.iter().find(|e| crate::node::kind(e) == "Key" && is_return_key_id(&e.identifier)).or_else(|| {
            after
                .iter()
                .rev()
                .find(|e| crate::node::kind(e) == "Key" && (!e.identifier.is_empty() || e.label.chars().count() > 1))
        });
    let submit =
        submit_el.map(|e| KeyboardKey { label: e.label.clone(), user_input_labels: e.user_input_labels.clone() });
    KeyboardKeys { space: Some(space), submit }
}

/// Request types: the cases of `-[AXPTranslator processTranslatorRequest:]`
pub mod request {
    /// An application's element by process (parameter `pid`)
    pub const APP_OBJECT: i64 = 1;
    /// Reverse-engineered `remoteAXService` protocol index: single-attribute request (kept intentionally as protocol documentation)
    pub const ATTRIBUTE: i64 = 2;
    pub const FRONTMOST_APP: i64 = 4;
    /// Several attributes (parameter `attributes`)
    pub const ATTRIBUTES: i64 = 5;
    /// The element at a point of the screen (parameters `point` and `displayId`)
    pub const HIT_TEST: i64 = 6;
    pub const TREE_DUMP: i64 = 11;
}

/// An `AXPTranslatorResponse`
#[derive(Debug, Clone)]
pub struct Response {
    pub request_type: i64,
    pub notification: i64,
    pub error: i64,
    pub object: Option<ObjectRef>,
    pub result: Obj,
}

impl Response {
    fn from_obj(o: Obj) -> Option<Self> {
        let Obj::Object { class, fields } = o else {
            return None;
        };
        if class != "AXPTranslatorResponse" {
            return None;
        }
        let mut request_type: Option<i64> = None;
        let mut notification: Option<i64> = None;
        let mut error: Option<i64> = None;
        let mut object: Option<Option<ObjectRef>> = None;
        let mut result: Option<Obj> = None;
        for (k, v) in fields {
            match k.as_str() {
                "associatedRequestType" if request_type.is_none() => {
                    request_type = Some(v.as_int().unwrap_or(0) as i64);
                }
                "notification" if notification.is_none() => {
                    notification = Some(v.as_int().unwrap_or(0) as i64);
                }
                "error" if error.is_none() => {
                    error = Some(v.as_int().unwrap_or(0) as i64);
                }
                "associatedTranslationObject" if object.is_none() => {
                    object = Some(tree::object_ref(&v));
                }
                "resultData" if result.is_none() => {
                    result = Some(v);
                }
                _ => {}
            }
        }
        Some(Self {
            request_type: request_type.unwrap_or(0),
            notification: notification.unwrap_or(0),
            error: error.unwrap_or(0),
            object: object.flatten(),
            result: result.unwrap_or(Obj::Null),
        })
    }
}

/// Why [`Session::walk_report`] stopped before visiting the whole tree
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WalkCutoff {
    /// Reached the element count limit
    ElementLimit,
    /// Reached the time budget
    Timeout,
    /// Reached the max nesting depth
    DepthLimit,
    /// One or more live elements could not be read
    Unreadable,
}

/// Which phase of a `remoteAXService` operation hit its timeout.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TimeoutPhase {
    /// Waiting to acquire the session's exclusive request lock (`Session::requests`).
    Lock,
    /// Caller's time budget had already elapsed before the request was sent.
    Budget,
    /// Writing the request frame(s) onto the stream did not complete in time.
    Write,
    /// Waiting for the matching reply frame(s) from the phone timed out.
    Reply,
}

impl std::fmt::Display for TimeoutPhase {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Lock => "lock",
            Self::Budget => "budget",
            Self::Write => "write",
            Self::Reply => "reply",
        })
    }
}

/// Which `remoteAXService` operation timed out.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TimeoutOp {
    /// Initial DTX handshake (`deviceAPIVersion`).
    DeviceApiVersion,
    /// `FRONTMOST_APP` (request type 4).
    FrontmostApp,
    /// `APP_OBJECT` (request type 1).
    AppObject,
    /// `ATTRIBUTES` (request type 5, single or pipelined batch).
    Attributes,
    /// `ATTRIBUTE` (request type 2).
    Attribute,
    /// `TREE_DUMP` (request type 11).
    TreeDump,
    /// Any other numeric `AXPTranslatorRequest` type.
    Request(i64),
}

impl TimeoutOp {
    pub fn from_request_type(request_type: i64) -> Self {
        match request_type {
            request::APP_OBJECT => Self::AppObject,
            request::ATTRIBUTE => Self::Attribute,
            request::FRONTMOST_APP => Self::FrontmostApp,
            request::ATTRIBUTES => Self::Attributes,
            request::TREE_DUMP => Self::TreeDump,
            other => Self::Request(other),
        }
    }
}

impl std::fmt::Display for TimeoutOp {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            Self::DeviceApiVersion => f.write_str("deviceAPIVersion"),
            Self::FrontmostApp => f.write_str("frontmost_app"),
            Self::AppObject => f.write_str("app_object"),
            Self::Attributes => f.write_str("attributes"),
            Self::Attribute => f.write_str("attribute"),
            Self::TreeDump => f.write_str("tree_dump"),
            Self::Request(n) => write!(f, "request({n})"),
        }
    }
}

/// Structured diagnostics for an [`AxError::Timeout`] or stalled-write I/O timeout (never carries screen text).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TimeoutDetail {
    /// Which request or handshake step timed out.
    pub op: TimeoutOp,
    /// Which phase inside the call hit the timeout.
    pub phase: TimeoutPhase,
    /// How long this call or phase waited before timing out.
    pub waited: Duration,
    /// Time budget allowed for this call or phase.
    pub budget: Duration,
    /// Number of non-matching/late reply frames passed over before timing out.
    pub skipped_replies: usize,
    /// Age of this AX session when the timeout occurred.
    pub session_age: Duration,
    /// Time since the last DTX frame of any kind was received on this session (`None` if no frame was ever received).
    pub since_last_frame: Option<Duration>,
}

impl std::fmt::Display for TimeoutDetail {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(
            f,
            "{} [phase={}, waited={}ms/{}ms",
            self.op,
            self.phase,
            self.waited.as_millis(),
            self.budget.as_millis()
        )?;
        if self.skipped_replies > 0 {
            write!(f, ", skipped={}", self.skipped_replies)?;
        }
        write!(f, ", session={}ms", self.session_age.as_millis())?;
        match self.since_last_frame {
            Some(d) => write!(f, ", last_frame={}ms", d.as_millis())?,
            None => f.write_str(", last_frame=none")?,
        }
        f.write_str("]")
    }
}

/// A pushed tree and when it came
#[cfg(feature = "debug-cmds")]
#[derive(Debug, Clone)]
pub struct PushedAt {
    pub tree: Pushed,
    pub at: Instant,
}

/// Where answers go while requests are out (one caller at a time, [`Session::requests`])
type Waiter = Arc<Mutex<Option<mpsc::UnboundedSender<Response>>>>;
/// Attribute requests sent at once in a walk: answers carry the element they are for, so they need no waiting one by
/// one (a walk of 57 elements took 2.5 s one at a time over USB). Kept at 12 rather than 64 to keep the pipeline full
/// without saturating `axauditd`'s serial main queue on the device.
const BATCH: usize = 12;

/// Single-attribute fallback list used only when `CHILDREN` (8) returns empty on a root or remote/web container.
const NAV_ORDER_FALLBACK: [i64; 1] = [attr::NAVIGATION_ORDER as i64];

/// Re-read attributes for a parent that discovered its children via [`NAV_ORDER_FALLBACK`].
const RECHECK_CHILDREN_AND_NAV: [i64; 2] = [attr::CHILDREN as i64, attr::NAVIGATION_ORDER as i64];

/// Whether a node whose batched `CHILDREN` (8) came back empty should fall back to an on-demand `NAVIGATION_ORDER` (9)
/// query. Restricting fallback to the root application element, cross-process `REMOTE_HOST` views, and `WebView` /
/// `Keyboard` containers (and skipping single-element `limit == 1` queries) preserves traversal of containers that
/// only expose VoiceOver navigation order without paying an unbatched IPC round-trip on every leaf element.
fn should_fallback_nav_order(depth: usize, e: &Element, limit: usize, walk_attrs: &[i64]) -> bool {
    limit > 1
        && walk_attrs.contains(&(attr::CHILDREN as i64))
        && !walk_attrs.contains(&(attr::NAVIGATION_ORDER as i64))
        && (depth == 0
            || e.traits & tree::trait_bit::REMOTE_HOST != 0
            || matches!(crate::node::kind(e), "WebView" | "Keyboard"))
}

#[cfg(test)]
#[derive(Default)]
struct ReadLoopStats {
    idle_skips: AtomicUsize,
    probe_skips: AtomicUsize,
    probe_fallbacks: AtomicUsize,
    full_decodes: AtomicUsize,
    tree_dumps_built: AtomicUsize,
}

pub struct Session<S> {
    writer: Arc<tokio::sync::Mutex<WriteHalf<S>>>,
    waiter: Waiter,
    /// Weak handle to `read_loop`'s watch sender so `receiver_count()` stays `0` unless a caller is actively in
    /// [`Session::wait_push`], and dropping `read_loop`'s sole `Arc` wakes any waiting subscriber on close.
    #[cfg(feature = "debug-cmds")]
    pushes: Weak<watch::Sender<Option<Arc<PushedAt>>>>,
    closed: watch::Receiver<bool>,
    /// Monotonic timestamp when [`Session::connect`] started (used for [`TimeoutDetail::session_age`]).
    opened_at: Instant,
    /// `0` if no DTX frame has ever been received; otherwise `1 + nanos_since_opened` of the latest received frame.
    last_frame_nanos: Arc<AtomicU64>,
    /// A request stopped halfway (cancelled, or its write failed): what is on the stream is no longer known (half a
    /// message written, an answer still to come for nobody), so the session counts as closed and is opened again
    abandoned: AtomicBool,
    /// Request types that previously timed out after being written onto the wire: a subsequent request of the same type
    /// cannot safely distinguish a late reply (especially an error or unkeyed reply), so reusing the session for that
    /// type abandons it and forces a clean reconnect.
    stale_request_types: Mutex<HashSet<i64>>,
    requests: tokio::sync::Mutex<()>,
    request_timeout: Duration,
    next_id: AtomicU32,
    reader: tokio::task::JoinHandle<()>,
    #[cfg(test)]
    test_stats: Arc<ReadLoopStats>,
}

impl<S> Drop for Session<S> {
    fn drop(&mut self) {
        self.reader.abort();
    }
}

/// One request on the stream: unless [`InFlight::done`] is called, dropping it (the request was cancelled, or failed
/// writing) abandons the session ([`Session::is_closed`]) and stops its reader, which would otherwise go on answering
/// the phone on a stream that may hold half a message; the answer channel is let go either way
struct InFlight<'a> {
    abandoned: &'a AtomicBool,
    waiter: &'a Waiter,
    reader: &'a tokio::task::JoinHandle<()>,
    done: bool,
}

impl InFlight<'_> {
    fn done(mut self) {
        self.done = true;
    }
}

impl Drop for InFlight<'_> {
    fn drop(&mut self) {
        if !self.done {
            self.abandoned.store(true, Ordering::SeqCst);
            self.reader.abort();
        }
        self.waiter.lock().unwrap_or_else(|p| p.into_inner()).take();
    }
}

/// Writing one request, at most this long: a stream that takes no more means the phone or the link stopped
const WRITE_TIMEOUT: Duration = Duration::from_secs(5);

/// A write that didn't finish in time: the link, not the service (an unanswered service is [`AxError::Timeout`],
/// which the daemon restarts it for).
fn write_stalled(detail: TimeoutDetail) -> AxError {
    AxError::Io(std::io::Error::new(std::io::ErrorKind::TimedOut, format!("writing {detail}")))
}

fn record_frame(opened_at: Instant, last_frame_nanos: &AtomicU64) {
    let nanos = opened_at.elapsed().as_nanos().min((u64::MAX - 1) as u128) as u64;
    last_frame_nanos.store(nanos + 1, Ordering::Release);
}

fn since_last_frame_at(opened_at: Instant, last_frame_nanos: &AtomicU64, now: Instant) -> Option<Duration> {
    let raw = last_frame_nanos.load(Ordering::Acquire);
    if raw == 0 {
        return None;
    }
    let last = opened_at + Duration::from_nanos(raw - 1);
    Some(now.saturating_duration_since(last))
}

fn build_timeout_detail(
    opened_at: Instant,
    last_frame_nanos: &AtomicU64,
    op: TimeoutOp,
    phase: TimeoutPhase,
    started: Instant,
    budget: Duration,
    skipped_replies: usize,
) -> TimeoutDetail {
    let now = Instant::now();
    TimeoutDetail {
        op,
        phase,
        waited: now.saturating_duration_since(started),
        budget,
        skipped_replies,
        session_age: now.saturating_duration_since(opened_at),
        since_last_frame: since_last_frame_at(opened_at, last_frame_nanos, now),
    }
}

async fn send<W: AsyncWrite + Unpin>(w: &mut W, bytes: &[u8]) -> Result<()> {
    w.write_all(bytes).await?;
    w.flush().await?;
    Ok(())
}

/// Appends one `ATTRIBUTES` (`request::ATTRIBUTES`) DTX frame directly into `out`, using the cached combined outer
/// `bplist00` template when available and falling back to dynamic encoding on sentinel collision.
fn push_attr_request(out: &mut Vec<u8>, id: u32, object: ObjectRef, attrs: &[i64]) {
    if archive::emit_attr_request_data(request::ATTRIBUTES, 0, object, attrs, CLIENT_TYPE, |len, write| {
        dtx::push_host_data_invocation_with(out, id, len, write);
    }) {
        return;
    }
    let params = [("attributes", Param::Ints(attrs.to_vec()))];
    let req = archive::encode_request(request::ATTRIBUTES, 0, Some(object), &params, CLIENT_TYPE);
    dtx::push_host_data_invocation(out, id, &archive::encode_data(&req));
}

/// The reply a message that wants one gets: `hostAPIVersion` is answered, anything else acknowledged
fn answer(frame: &Frame, selector: Option<&str>) -> Option<Vec<u8>> {
    if !frame.expects_reply {
        return None;
    }
    let value = (selector == Some("hostAPIVersion")).then(|| Value::Integer(HOST_API_VERSION.into()));
    Some(dtx::reply(frame, value))
}

struct PendingEntry<T> {
    object: ObjectRef,
    meta: T,
}

/// O(1) pending-request map keyed by `(pid, id)` with FIFO fallback when a response omits its object
struct PendingMap<T> {
    by_id: HashMap<(i64, u64), PendingEntry<T>>,
    order: VecDeque<(i64, u64)>,
}

impl<T> PendingMap<T> {
    fn new() -> Self {
        Self { by_id: HashMap::new(), order: VecDeque::new() }
    }

    fn len(&self) -> usize {
        self.by_id.len()
    }

    fn is_empty(&self) -> bool {
        self.by_id.is_empty()
    }

    fn contains(&self, object: ObjectRef) -> bool {
        self.by_id.contains_key(&(object.pid, object.id))
    }

    fn insert(&mut self, object: ObjectRef, meta: T) {
        let key = (object.pid, object.id);
        if self.by_id.insert(key, PendingEntry { object, meta }).is_none() {
            self.order.push_back(key);
        }
    }

    fn take(&mut self, object: Option<ObjectRef>) -> Option<PendingEntry<T>> {
        if let Some(a) = object {
            return self.by_id.remove(&(a.pid, a.id));
        }
        // Without an object on the response, match the oldest still waiting (answers come in order)
        while let Some(key) = self.order.pop_front() {
            if let Some(entry) = self.by_id.remove(&key) {
                return Some(entry);
            }
        }
        None
    }
}

impl<S: AsyncRead + AsyncWrite + Unpin + Send + 'static> Session<S> {
    /// Handshake on a fresh connection to the service, within `wait`
    pub async fn connect(stream: S, wait: Duration) -> Result<Self> {
        let opened_at = Instant::now();
        let deadline = tokio::time::Instant::now() + wait;
        let last_frame_nanos = Arc::new(AtomicU64::new(0));
        let make_hs_detail = |phase: TimeoutPhase| {
            build_timeout_detail(opened_at, &last_frame_nanos, TimeoutOp::DeviceApiVersion, phase, opened_at, wait, 0)
        };
        let (reader, mut writer) = tokio::io::split(stream);
        let mut reader = BufReader::with_capacity(64 * 1024, reader);
        let capabilities = archive::encode_int_dict(&[
            ("com.apple.private.DTXBlockCompression", 0),
            ("com.apple.private.DTXConnection", 1),
        ]);
        let cap_msg = dtx::invocation(1, "_notifyOfPublishedCapabilities:", vec![capabilities], false);
        tokio::time::timeout_at(deadline, send(&mut writer, &cap_msg))
            .await
            .map_err(|_| write_stalled(make_hs_detail(TimeoutPhase::Write)))??;
        let ver_msg = dtx::invocation(2, "deviceAPIVersion", Vec::new(), true);
        tokio::time::timeout_at(deadline, send(&mut writer, &ver_msg))
            .await
            .map_err(|_| write_stalled(make_hs_detail(TimeoutPhase::Write)))??;
        loop {
            let f = tokio::time::timeout_at(deadline, dtx::read_frame(&mut reader))
                .await
                .map_err(|_| AxError::Timeout(make_hs_detail(TimeoutPhase::Reply)))??;
            record_frame(opened_at, &last_frame_nanos);
            let sel = f.expects_reply.then(|| f.selector()).flatten();
            if let Some(b) = answer(&f, sel.as_deref()) {
                tokio::time::timeout_at(deadline, send(&mut writer, &b))
                    .await
                    .map_err(|_| write_stalled(make_hs_detail(TimeoutPhase::Write)))??;
            }
            if f.identifier == 2 && f.conversation % 2 == 1 {
                break;
            }
        }
        // The translator answers only a client that needs accessibility; it then pushes the screen's tree after
        // every change
        let yes = archive::encode_scalar(Value::Boolean(true));
        let need_msg = dtx::invocation(3, "clientNeedsAccessibility:", vec![yes], false);
        tokio::time::timeout_at(deadline, send(&mut writer, &need_msg))
            .await
            .map_err(|_| write_stalled(make_hs_detail(TimeoutPhase::Write)))??;

        let writer = Arc::new(tokio::sync::Mutex::new(writer));
        let waiter: Waiter = Arc::default();
        #[cfg(feature = "debug-cmds")]
        let push_tx = Arc::new(watch::Sender::new(None));
        #[cfg(feature = "debug-cmds")]
        let pushes = Arc::downgrade(&push_tx);
        let (closed_tx, closed) = watch::channel(false);
        #[cfg(test)]
        let test_stats = Arc::new(ReadLoopStats::default());
        let reader = tokio::spawn(read_loop(
            reader,
            writer.clone(),
            waiter.clone(),
            #[cfg(feature = "debug-cmds")]
            push_tx,
            closed_tx,
            opened_at,
            last_frame_nanos.clone(),
            #[cfg(test)]
            test_stats.clone(),
        ));
        Ok(Self {
            writer,
            waiter,
            #[cfg(feature = "debug-cmds")]
            pushes,
            closed,
            opened_at,
            last_frame_nanos,
            abandoned: AtomicBool::new(false),
            stale_request_types: Mutex::default(),
            requests: tokio::sync::Mutex::new(()),
            request_timeout: REQUEST_TIMEOUT,
            next_id: AtomicU32::new(4),
            reader,
            #[cfg(test)]
            test_stats,
        })
    }
}

#[cfg_attr(any(test, feature = "debug-cmds"), allow(clippy::too_many_arguments))]
async fn read_loop<S: AsyncRead + AsyncWrite + Unpin + Send>(
    mut reader: BufReader<ReadHalf<S>>,
    writer: Arc<tokio::sync::Mutex<WriteHalf<S>>>,
    waiter: Waiter,
    #[cfg(feature = "debug-cmds")] pushes: Arc<watch::Sender<Option<Arc<PushedAt>>>>,
    closed: watch::Sender<bool>,
    opened_at: Instant,
    last_frame_nanos: Arc<AtomicU64>,
    #[cfg(test)] stats: Arc<ReadLoopStats>,
) {
    loop {
        let f = match dtx::read_frame(&mut reader).await {
            Ok(f) => f,
            Err(e) => {
                tracing::debug!("remoteAXService closed: {e}");
                break;
            }
        };
        record_frame(opened_at, &last_frame_nanos);
        let sel = f.selector();
        // a reply that can't be written in time: the link stopped, the session is done.
        // Always acknowledge before skipping unconsumed frames: the phone requires a DTX ACK for every message with
        // `expects_reply` even when its payload is discarded.
        if let Some(b) = answer(&f, sel.as_deref())
            && !matches!(
                tokio::time::timeout(WRITE_TIMEOUT, async { send(&mut *writer.lock().await, &b).await }).await,
                Ok(Ok(()))
            )
        {
            break;
        }
        if sel.as_deref() != Some("processDataFromRemoteDevice:") {
            continue;
        }
        #[cfg(feature = "debug-cmds")]
        let want_push = pushes.receiver_count() > 0;
        #[cfg(not(feature = "debug-cmds"))]
        let want_push = false;
        let has_waiter = waiter.lock().unwrap_or_else(|p| p.into_inner()).is_some();
        if !want_push && !has_waiter {
            #[cfg(test)]
            stats.idle_skips.fetch_add(1, Ordering::Relaxed);
            continue;
        }
        let Some(arg0) = f.aux.first() else { continue };
        let borrowed_inner = archive::probe_root_data(arg0);
        if !want_push {
            // A waiter is active: only fast-drop frames whose top-level bplist fields prove they are unsolicited pushes
            // (`associatedRequestType == TREE_DUMP` or `notification != 0`). Any probe failure falls back to full decode.
            match borrowed_inner.and_then(archive::probe_response_header) {
                Some((request_type, notification)) if request_type == request::TREE_DUMP || notification != 0 => {
                    #[cfg(test)]
                    stats.probe_skips.fetch_add(1, Ordering::Relaxed);
                    tracing::debug!(
                        "remoteAXService: skipped unsolicited push (request type {}, notification {})",
                        request_type,
                        notification
                    );
                    continue;
                }
                Some(_) => {}
                None => {
                    #[cfg(test)]
                    stats.probe_fallbacks.fetch_add(1, Ordering::Relaxed);
                }
            }
        }
        // an NSData holding the archived response
        let owned_inner;
        let inner: &[u8] = match borrowed_inner {
            Some(slice) => slice,
            None => match f.first_arg() {
                Some(Obj::Data(b)) => {
                    owned_inner = b;
                    &owned_inner
                }
                _ => continue,
            },
        };
        #[cfg(test)]
        stats.full_decodes.fetch_add(1, Ordering::Relaxed);
        let Some(r) = archive::decode(inner).ok().and_then(Response::from_obj) else { continue };
        tracing::debug!(
            "remoteAXService: response to request type {}, notification {}, error {}, result {}",
            r.request_type,
            r.notification,
            r.error,
            describe(&r.result)
        );
        if let Some(dump) = r.result.field("treeDump").and_then(Obj::as_array) {
            #[cfg(feature = "debug-cmds")]
            if pushes.receiver_count() > 0 {
                let kind = r.result.field("treeDumpType").and_then(Obj::as_str).unwrap_or("");
                #[cfg(test)]
                stats.tree_dumps_built.fetch_add(1, Ordering::Relaxed);
                if let Some(tree) = tree::from_dump(dump, kind) {
                    pushes.send_replace(Some(Arc::new(PushedAt { tree, at: Instant::now() })));
                }
            }
            #[cfg(not(feature = "debug-cmds"))]
            let _ = dump;
            continue;
        }
        if r.notification != 0 || r.request_type == request::TREE_DUMP {
            continue;
        }
        if let Some(w) = waiter.lock().unwrap_or_else(|p| p.into_inner()).as_ref() {
            let _ = w.send(r);
        }
    }
    waiter.lock().unwrap_or_else(|p| p.into_inner()).take();
    closed.send_replace(true);
}

/// A result's shape for the debug log: its class and field names (no screen text)
fn describe(o: &Obj) -> String {
    match o {
        Obj::Object { class, fields } => {
            format!("{class}{{{}}}", fields.iter().map(|(k, _)| k.as_str()).collect::<Vec<_>>().join(","))
        }
        Obj::Array(a) => format!("[{} items]", a.len()),
        Obj::Dict(d) => format!("{{{} entries}}", d.len()),
        Obj::Null => "null".into(),
        _ => "scalar".into(),
    }
}

impl<S: AsyncRead + AsyncWrite + Unpin + Send + 'static> Session<S> {
    /// Registers for the next answers, once the stream is known to be open (checked after registering: a stream
    /// that closed in between would otherwise leave the request waiting out its timeout)
    fn start(&self) -> Result<(mpsc::UnboundedReceiver<Response>, InFlight<'_>)> {
        let (tx, rx) = mpsc::unbounded_channel();
        *self.waiter.lock().unwrap_or_else(|p| p.into_inner()) = Some(tx);
        let flight = InFlight { abandoned: &self.abandoned, waiter: &self.waiter, reader: &self.reader, done: false };
        if self.is_closed() {
            flight.done();
            return Err(AxError::Closed);
        }
        Ok((rx, flight))
    }

    /// Sets the per-request reply timeout for this session (defaults to [`REQUEST_TIMEOUT`]).
    /// A zero duration is ignored so requests always get a non-zero wait.
    pub fn with_request_timeout(mut self, timeout: Duration) -> Self {
        if !timeout.is_zero() {
            self.request_timeout = timeout;
        }
        self
    }

    /// Configured per-request reply timeout for this session.
    pub fn request_timeout(&self) -> Duration {
        self.request_timeout
    }

    pub fn is_closed(&self) -> bool {
        *self.closed.borrow() || self.abandoned.load(Ordering::SeqCst)
    }

    fn abandon(&self) {
        self.abandoned.store(true, Ordering::SeqCst);
        self.reader.abort();
    }

    fn timeout_detail(
        &self,
        op: TimeoutOp,
        phase: TimeoutPhase,
        started: Instant,
        budget: Duration,
        skipped_replies: usize,
    ) -> TimeoutDetail {
        build_timeout_detail(self.opened_at, &self.last_frame_nanos, op, phase, started, budget, skipped_replies)
    }

    /// Waits up to `timeout` for a tree pushed after `since`, preferring a complete one: an initial tree is
    /// returned only when no complete one follows within `timeout`
    #[cfg(feature = "debug-cmds")]
    pub async fn wait_push(&self, since: Instant, timeout: Duration) -> Option<Arc<PushedAt>> {
        if self.is_closed() {
            return None;
        }
        let mut rx = {
            let tx = self.pushes.upgrade()?;
            tx.subscribe()
        };
        let mut closed = self.closed.clone();
        let deadline = tokio::time::Instant::now() + timeout;
        loop {
            let cur = rx.borrow_and_update().clone();
            if let Some(p) = &cur
                && p.at > since
                && !p.tree.initial
            {
                return cur;
            }
            if self.is_closed() {
                return cur.filter(|p| p.at > since);
            }
            let changed = tokio::select! {
                r = tokio::time::timeout_at(deadline, rx.changed()) => r,
                _ = closed.wait_for(|c| *c) => return cur.filter(|p| p.at > since),
            };
            match changed {
                Ok(Ok(())) => continue,
                _ => return cur.filter(|p| p.at > since),
            }
        }
    }

    /// One request, answered within this session's [`Self::request_timeout`]. An answer to another request (one that
    /// came too late for it) is passed over
    pub async fn request(
        &self,
        request_type: i64,
        object: Option<ObjectRef>,
        params: &[(&str, Param)],
    ) -> Result<Response> {
        self.request_within(request_type, object, params, self.request_timeout).await
    }

    /// Like [`Self::request`], bounding lock acquisition, socket send, and reply wait to a single `budget`.
    pub async fn request_within(
        &self,
        request_type: i64,
        object: Option<ObjectRef>,
        params: &[(&str, Param)],
        budget: Duration,
    ) -> Result<Response> {
        self.request_matching_within(request_type, object, params, budget, |_| true).await
    }

    async fn request_matching_within<F>(
        &self,
        request_type: i64,
        object: Option<ObjectRef>,
        params: &[(&str, Param)],
        budget: Duration,
        mut accept: F,
    ) -> Result<Response>
    where
        F: FnMut(&Response) -> bool,
    {
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        let started = Instant::now();
        let started_tokio = tokio::time::Instant::now();
        let deadline = started_tokio + budget;
        let op = TimeoutOp::from_request_type(request_type);
        let _one = match tokio::time::timeout_at(deadline, self.requests.lock()).await {
            Ok(g) => g,
            Err(_) => return Err(AxError::Timeout(self.timeout_detail(op, TimeoutPhase::Lock, started, budget, 0))),
        };
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        if self.stale_request_types.lock().unwrap_or_else(|p| p.into_inner()).contains(&request_type) {
            // A previous request of this exact type timed out on the wire; late replies (especially errors or unkeyed
            // responses like `APP_OBJECT` / `FRONTMOST_APP`) cannot be safely distinguished, so force a clean session.
            self.abandon();
            return Err(AxError::Closed);
        }
        if tokio::time::Instant::now() >= deadline {
            return Err(AxError::Timeout(self.timeout_detail(op, TimeoutPhase::Budget, started, budget, 0)));
        }
        let (mut rx, flight) = self.start()?;
        let mut closed = self.closed.clone();
        let r = async {
            let id = self.next_id.fetch_add(1, Ordering::Relaxed);
            let mut msg = Vec::new();
            let used_template = if let (Some(o), [("attributes", Param::Ints(attrs))]) = (object, params) {
                archive::emit_attr_request_data(request_type, 0, o, attrs, CLIENT_TYPE, |len, write| {
                    dtx::push_host_data_invocation_with(&mut msg, id, len, write);
                })
            } else {
                false
            };
            if !used_template {
                let body = archive::encode_data(&archive::encode_request(request_type, 0, object, params, CLIENT_TYPE));
                dtx::push_host_data_invocation(&mut msg, id, &body);
            }
            let per_write = tokio::time::Instant::now() + WRITE_TIMEOUT;
            let write_deadline = per_write.min(deadline);
            let write_budget = write_deadline.saturating_duration_since(started_tokio);
            match tokio::time::timeout_at(write_deadline, async { send(&mut *self.writer.lock().await, &msg).await })
                .await
            {
                Ok(r) => r?,
                Err(_) => {
                    return Err(write_stalled(self.timeout_detail(op, TimeoutPhase::Write, started, write_budget, 0)));
                }
            }
            let mut skipped_replies = 0usize;
            loop {
                let r = tokio::select! {
                    r = tokio::time::timeout_at(deadline, rx.recv()) => match r {
                        Ok(Some(r)) => r,
                        Ok(None) => return Err(AxError::Closed),
                        Err(_) => {
                            self.stale_request_types.lock().unwrap_or_else(|p| p.into_inner()).insert(request_type);
                            return Ok(Err(AxError::Timeout(self.timeout_detail(
                                op,
                                TimeoutPhase::Reply,
                                started,
                                budget,
                                skipped_replies,
                            ))));
                        }
                    },
                    _ = closed.wait_for(|c| *c) => return Err(AxError::Closed),
                };
                let same_object = object.is_none_or(|o| r.object.is_none_or(|a| (a.pid, a.id) == (o.pid, o.id)));
                if r.request_type == request_type && same_object && accept(&r) {
                    return Ok(Ok(r));
                }
                skipped_replies += 1;
                tracing::debug!("remoteAXService: passed over a late answer to request type {}", r.request_type);
            }
        }
        .await;
        // written whole: an unanswered request (a timeout) leaves the stream as it was; a late answer is passed over
        let r = match r {
            Ok(r) => {
                flight.done();
                r
            }
            Err(e) => return Err(e),
        };
        let r = r?;
        if r.error != 0 {
            return Err(AxError::Protocol(format!("request type {request_type} failed: error {}", r.error)));
        }
        Ok(r)
    }

    /// The frontmost application's element, bounded to `budget.min(self.request_timeout())`.
    pub async fn frontmost_app_within(&self, budget: Duration) -> Result<ObjectRef> {
        let r = self.request_within(request::FRONTMOST_APP, None, &[], budget.min(self.request_timeout)).await?;
        tree::object_ref(&r.result).ok_or_else(|| AxError::Protocol("no frontmost app".into()))
    }

    /// The application element of process `pid` (in front or not), bounded to `budget.min(self.request_timeout())`.
    pub async fn app_object_within(&self, pid: i64, budget: Duration) -> Result<ObjectRef> {
        let r = self
            .request_matching_within(
                request::APP_OBJECT,
                None,
                &[("pid", Param::Int(pid))],
                budget.min(self.request_timeout),
                // Sessions with a prior timed-out `APP_OBJECT` are already abandoned by `request_matching_within`, so
                // an untainted session safely accepts explicit empty/error answers while still skipping stray objects
                // belonging to another PID.
                |r| r.error != 0 || tree::object_ref(&r.result).is_none_or(|o| o.pid == pid),
            )
            .await
            .map_err(|e| match e {
                AxError::Protocol(msg) => AxError::Protocol(format!("no application element for pid {pid} ({msg})")),
                other => other,
            })?;
        match tree::object_ref(&r.result) {
            Some(o) if o.pid == pid => Ok(o),
            Some(o) => Err(AxError::Protocol(format!("application element pid mismatch: wanted {pid}, got {}", o.pid))),
            None => Err(AxError::Protocol(format!("no application element for pid {pid}"))),
        }
    }

    /// The element on top at the point `(x, y)` of the screen, whichever process draws it (an app's, a web page's,
    /// an alert's, a key's): one request, 10 to 13 ms (iPhone19,4, iOS 27.3, Wi-Fi). `display`: the display to ask
    /// about. Without it this foldable answered for its first display, the cover, also while the inner one was lit.
    /// `None`: the phone's error to this point (nothing there, or it can't tell).
    ///
    /// Request type 6 (`-[AXPTranslator_iOS processHitTest:]`, iOS 27.2 simulator runtime): parameters `point` (an
    /// NSValue of a CGPoint), `displayId` and optionally `contextId`. It names no element: with one named by process
    /// alone the phone answers error 7 (there is no `rawElementData` to hit-test from), with none it asks the
    /// system-wide element (`AXUIElementCopyElementUsingDisplayIdAtPosition`). The element comes back by the same
    /// pid and object ID as the tree walk gives it (native elements, a web page's text fields); for a web page's
    /// checkbox or radio button it is the text element inside the control
    pub async fn element_at_within(
        &self,
        x: f64,
        y: f64,
        display: Option<i64>,
        budget: Duration,
    ) -> Result<Option<ObjectRef>> {
        let mut params = vec![("point", Param::Point(x, y))];
        if let Some(d) = display {
            params.push(("displayId", Param::Int(d)));
        }
        match self.request_within(request::HIT_TEST, None, &params, budget.min(self.request_timeout)).await {
            Ok(r) => Ok(tree::object_ref(&r.result)),
            Err(AxError::Protocol(why)) => {
                tracing::debug!("remoteAXService: no element at ({x}, {y}): {why}");
                Ok(None)
            }
            Err(e) => Err(e),
        }
    }

    /// One element's requested attributes in a single round-trip, without walking its children.
    /// Returns `Ok(None)` when the element is gone or could not be read.
    pub async fn element_attrs_within(
        &self,
        object: ObjectRef,
        attrs: &[i64],
        budget: Duration,
    ) -> Result<Option<Element>> {
        let (mut elements, _) = self.walk_report_attrs(object, 1, budget, 0, attrs).await?;
        Ok((!elements.is_empty()).then(|| elements.swap_remove(0)))
    }

    /// Reads a small batch of elements' `attrs` in one pipelined write/receive cycle, preserving order for those that
    /// answered without error.
    async fn fetch_batch_within(
        &self,
        objects: &[ObjectRef],
        attrs: &[i64],
        deadline: tokio::time::Instant,
    ) -> Result<Vec<(Element, Vec<ObjectRef>)>> {
        if objects.is_empty() {
            return Ok(Vec::new());
        }
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        let _one = match tokio::time::timeout_at(deadline, self.requests.lock()).await {
            Ok(g) => g,
            Err(_) => {
                return Err(AxError::Timeout(self.timeout_detail(
                    TimeoutOp::Attributes,
                    TimeoutPhase::Lock,
                    Instant::now(),
                    Duration::ZERO,
                    0,
                )));
            }
        };
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        if self.stale_request_types.lock().unwrap_or_else(|p| p.into_inner()).contains(&request::ATTRIBUTES) {
            self.abandon();
            return Err(AxError::Closed);
        }
        if tokio::time::Instant::now() >= deadline {
            return Err(AxError::Timeout(self.timeout_detail(
                TimeoutOp::Attributes,
                TimeoutPhase::Budget,
                Instant::now(),
                Duration::ZERO,
                0,
            )));
        }
        let (mut rx, flight) = self.start()?;
        let mut closed = self.closed.clone();
        let mut pending: PendingMap<usize> = PendingMap::new();
        let mut write_buf = Vec::new();
        let mut slots: Vec<Option<(Element, Vec<ObjectRef>)>> = vec![None; objects.len()];
        let mut seen = HashSet::new();
        for (idx, &o) in objects.iter().enumerate() {
            if !seen.insert((o.pid, o.id)) {
                continue;
            }
            let id = self.next_id.fetch_add(1, Ordering::Relaxed);
            push_attr_request(&mut write_buf, id, o, attrs);
            pending.insert(o, idx);
        }
        if pending.is_empty() {
            flight.done();
            return Ok(Vec::new());
        }
        let write_started = Instant::now();
        let now = tokio::time::Instant::now();
        let write_wait = WRITE_TIMEOUT + Duration::from_millis(5) * pending.len() as u32;
        let write_deadline = (now + write_wait).min(deadline);
        let write_budget = write_deadline.saturating_duration_since(now);
        match tokio::time::timeout_at(write_deadline, async { send(&mut *self.writer.lock().await, &write_buf).await })
            .await
        {
            Ok(r) => r?,
            Err(_) => {
                return Err(write_stalled(self.timeout_detail(
                    TimeoutOp::Attributes,
                    TimeoutPhase::Write,
                    write_started,
                    write_budget,
                    0,
                )));
            }
        }
        let recv_started = Instant::now();
        let recv_wait = self.request_timeout + Duration::from_millis(20) * pending.len() as u32;
        let recv_deadline = (tokio::time::Instant::now() + recv_wait).min(deadline);
        let mut skipped = 0usize;
        while !pending.is_empty() {
            let r = tokio::select! {
                r = tokio::time::timeout_at(recv_deadline, rx.recv()) => match r {
                    Ok(Some(r)) => r,
                    Ok(None) => return Err(AxError::Closed),
                    Err(_) => {
                        return Err(AxError::Timeout(self.timeout_detail(
                            TimeoutOp::Attributes,
                            TimeoutPhase::Reply,
                            recv_started,
                            recv_wait,
                            skipped,
                        )));
                    }
                },
                _ = closed.wait_for(|c| *c) => return Err(AxError::Closed),
            };
            if r.request_type != request::ATTRIBUTES {
                skipped += 1;
                continue;
            }
            let Some(entry) = pending.take(r.object) else {
                skipped += 1;
                continue;
            };
            if r.error == 0 {
                slots[entry.meta] = Some(tree::element(Some(entry.object), &r.result, None, 1));
            }
        }
        flight.done();
        Ok(slots.into_iter().flatten().collect())
    }

    /// Reads the on-screen keyboard's `space` and return/submit keys without walking the whole screen (2–3 round
    /// trips: `app`'s children list, then a pipelined batch on its trailing children, plus one fallback
    /// container step when the keyboard lives inside a `Keyboard` / `REMOTE_HOST` child).
    pub async fn keyboard_keys_within(&self, app: ObjectRef, budget: Duration) -> Result<KeyboardKeys> {
        let deadline = tokio::time::Instant::now() + budget;
        let root_attrs = [attr::CHILDREN as i64, attr::NAVIGATION_ORDER as i64];
        let root_batch = self.fetch_batch_within(&[app], &root_attrs, deadline).await?;
        let Some((_, kids)) = root_batch.into_iter().next() else {
            return Ok(KeyboardKeys::default());
        };
        if kids.is_empty() {
            return Ok(KeyboardKeys::default());
        }
        let start = kids.len().saturating_sub(KEYBOARD_TAIL);
        let tail = self.fetch_batch_within(&kids[start..], &attr::KEYBOARD_KEY, deadline).await?;
        let els: Vec<Element> = tail.iter().map(|(e, _)| e.clone()).collect();
        let found = extract_keyboard_keys(&els);
        if found.space.is_some() {
            return Ok(found);
        }
        // Keyboard hosted inside a `Keyboard` (`xc_type == 19`) or `REMOTE_HOST` container at the tail of `app`
        for (e, sub_kids) in tail.into_iter().rev() {
            if sub_kids.is_empty() {
                continue;
            }
            let maybe_kb = crate::node::kind(&e) == "Keyboard"
                || e.traits & tree::trait_bit::REMOTE_HOST != 0
                || sub_kids.len() >= 8;
            if !maybe_kb {
                continue;
            }
            let sub_start = sub_kids.len().saturating_sub(KEYBOARD_TAIL);
            let sub = self.fetch_batch_within(&sub_kids[sub_start..], &attr::KEYBOARD_KEY, deadline).await?;
            let sub_els: Vec<Element> = sub.into_iter().map(|(el, _)| el).collect();
            let sub_found = extract_keyboard_keys(&sub_els);
            if sub_found.space.is_some() {
                return Ok(sub_found);
            }
        }
        Ok(KeyboardKeys::default())
    }

    /// `root` and the elements under it, depth first in reading order, each with [`attr::WALK`]: at most `limit` of
    /// them, within `budget`. Requests are pipelined with a sliding window of up to `BATCH` in flight. Elements with
    /// any of the traits `prune` are listed, but not walked into. Returns the specific [`WalkCutoff`] reason when the
    /// walk stopped early.
    ///
    /// This is how the screen is read: the phone pushes a tree by itself only when the frontmost app changes (and on
    /// connecting), not when an app changes its own screen (iPhone 15 Pro Max, iOS 27.2.1, 2026-11-15).
    /// Asking for a tree dump (request type 11) closes the connection
    pub async fn walk_report(
        &self,
        root: ObjectRef,
        limit: usize,
        budget: Duration,
        prune: u64,
    ) -> Result<(Vec<Element>, Option<WalkCutoff>)> {
        self.walk_report_attrs(root, limit, budget, prune, &attr::WALK).await
    }

    async fn walk_report_attrs(
        &self,
        root: ObjectRef,
        limit: usize,
        budget: Duration,
        prune: u64,
        walk_attrs: &[i64],
    ) -> Result<(Vec<Element>, Option<WalkCutoff>)> {
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        if limit == 0 {
            return Ok((Vec::new(), Some(WalkCutoff::ElementLimit)));
        }
        let deadline = tokio::time::Instant::now() + budget;
        let _one = match tokio::time::timeout_at(deadline, self.requests.lock()).await {
            Ok(g) => g,
            Err(_) => return Ok((Vec::new(), Some(WalkCutoff::Timeout))),
        };
        if self.is_closed() {
            return Err(AxError::Closed);
        }
        if self.stale_request_types.lock().unwrap_or_else(|p| p.into_inner()).contains(&request::ATTRIBUTES) {
            self.abandon();
            return Err(AxError::Closed);
        }
        if tokio::time::Instant::now() >= deadline {
            return Ok((Vec::new(), Some(WalkCutoff::Timeout)));
        }

        let mut parsed: HashMap<(i64, u64), (Element, Vec<ObjectRef>)> = HashMap::new();
        let mut seen = HashSet::from([(root.pid, root.id)]);
        let mut frontier: VecDeque<(ObjectRef, usize, Option<ObjectRef>)> = VecDeque::from([(root, 0, None)]);
        let mut nav_fallback_frontier: VecDeque<(ObjectRef, usize, Option<ObjectRef>)> = VecDeque::new();
        let mut used_nav_fallback: HashSet<(i64, u64)> = HashSet::new();
        let mut missing: Vec<(ObjectRef, ObjectRef)> = Vec::new();
        let mut cutoff = None;
        // Set whenever we stop early with in-flight requests or an interrupted write on the wire, so dropping
        // `InFlight` without `done()` marks this session closed and prevents late replies from polluting the next read.
        let mut leave_abandoned = false;

        let (mut rx, flight) = self.start()?;
        let mut closed = self.closed.clone();
        // Metadata: (depth, parent, is_nav_fallback)
        let mut pending: PendingMap<(usize, Option<ObjectRef>, bool)> = PendingMap::new();
        let mut normal_pending: usize = 0;
        let mut write_buf = Vec::new();
        let mut stop_dispatch = false;
        let mut batch_skipped = 0usize;

        let walk_res: Result<Result<()>> = async {
            loop {
                if tokio::time::Instant::now() >= deadline {
                    if !pending.is_empty() || !frontier.is_empty() || !nav_fallback_frontier.is_empty() {
                        cutoff.get_or_insert(WalkCutoff::Timeout);
                        if !pending.is_empty() {
                            leave_abandoned = true;
                        }
                    }
                    break;
                }

                if !stop_dispatch && (!nav_fallback_frontier.is_empty() || !frontier.is_empty()) {
                    let mut sent_any = 0usize;
                    write_buf.clear();
                    if parsed.len() >= limit {
                        if !frontier.is_empty() {
                            cutoff = Some(WalkCutoff::ElementLimit);
                            stop_dispatch = true;
                        } else {
                            // `parsed.len() == limit` with an empty normal frontier, yet a container still has a
                            // deferred `NAVIGATION_ORDER` fallback. Probe it so `WalkCutoff::ElementLimit` is reported
                            // iff unseen children exist behind it (and `None` when genuinely empty).
                            let nav_avail = BATCH.saturating_sub(pending.len());
                            let nav_to_send = nav_fallback_frontier.len().min(nav_avail);
                            for _ in 0..nav_to_send {
                                let Some((o, depth, parent)) = nav_fallback_frontier.pop_front() else { break };
                                let id = self.next_id.fetch_add(1, Ordering::Relaxed);
                                push_attr_request(&mut write_buf, id, o, &NAV_ORDER_FALLBACK);
                                pending.insert(o, (depth, parent, true));
                                sent_any += 1;
                            }
                        }
                    } else {
                        // First schedule any conditional `NAVIGATION_ORDER` fallbacks (they refine already-parsed nodes
                        // and do not consume additional `limit` slots). Skip dispatching them while normal slots are
                        // already full and `frontier` already guarantees `ElementLimit` if in-flight nodes succeed.
                        if parsed.len() + normal_pending < limit || frontier.is_empty() {
                            let nav_avail = BATCH.saturating_sub(pending.len());
                            let nav_to_send = nav_fallback_frontier.len().min(nav_avail);
                            for _ in 0..nav_to_send {
                                let Some((o, depth, parent)) = nav_fallback_frontier.pop_front() else { break };
                                let id = self.next_id.fetch_add(1, Ordering::Relaxed);
                                push_attr_request(&mut write_buf, id, o, &NAV_ORDER_FALLBACK);
                                pending.insert(o, (depth, parent, true));
                                sent_any += 1;
                            }
                        }
                        if !frontier.is_empty() {
                            let avail_window = BATCH.saturating_sub(pending.len());
                            let avail_limit = limit.saturating_sub(parsed.len() + normal_pending);
                            let to_send = frontier.len().min(avail_window).min(avail_limit);
                            for _ in 0..to_send {
                                let Some((o, depth, parent)) = frontier.pop_front() else { break };
                                let id = self.next_id.fetch_add(1, Ordering::Relaxed);
                                push_attr_request(&mut write_buf, id, o, walk_attrs);
                                pending.insert(o, (depth, parent, false));
                                normal_pending += 1;
                                sent_any += 1;
                            }
                        }
                    }
                    if sent_any > 0 {
                        let write_started = Instant::now();
                        let now = tokio::time::Instant::now();
                        let write_wait = WRITE_TIMEOUT + Duration::from_millis(5) * sent_any as u32;
                        let per_write_deadline = now + write_wait;
                        let write_deadline = per_write_deadline.min(deadline);
                        let write_budget = write_deadline.saturating_duration_since(now);
                        match tokio::time::timeout_at(write_deadline, async {
                            send(&mut *self.writer.lock().await, &write_buf).await
                        })
                        .await
                        {
                            Ok(r) => r?,
                            Err(_) if !parsed.is_empty() && deadline <= per_write_deadline => {
                                cutoff.get_or_insert(WalkCutoff::Timeout);
                                leave_abandoned = true;
                                break;
                            }
                            Err(_) => {
                                return Err(write_stalled(self.timeout_detail(
                                    TimeoutOp::Attributes,
                                    TimeoutPhase::Write,
                                    write_started,
                                    write_budget,
                                    0,
                                )));
                            }
                        }
                    }
                }

                if pending.is_empty() {
                    break;
                }

                let now = tokio::time::Instant::now();
                if now >= deadline {
                    cutoff.get_or_insert(WalkCutoff::Timeout);
                    leave_abandoned = true;
                    break;
                }
                let recv_started = Instant::now();
                let recv_wait = self.request_timeout + Duration::from_millis(20) * pending.len() as u32;
                let per_batch_deadline = now + recv_wait;
                let recv_deadline = per_batch_deadline.min(deadline);
                let first = tokio::select! {
                    r = tokio::time::timeout_at(recv_deadline, rx.recv()) => match r {
                        Ok(Some(r)) => r,
                        Ok(None) => return Err(AxError::Closed),
                        Err(_) if deadline <= per_batch_deadline => {
                            cutoff.get_or_insert(WalkCutoff::Timeout);
                            leave_abandoned = true;
                            break;
                        }
                        Err(_) => {
                            return Ok(Err(AxError::Timeout(self.timeout_detail(
                                TimeoutOp::Attributes,
                                TimeoutPhase::Reply,
                                recv_started,
                                recv_wait,
                                batch_skipped,
                            ))));
                        }
                    },
                    _ = closed.wait_for(|c| *c) => return Err(AxError::Closed),
                };

                let mut process = |r: Response| -> bool {
                    if r.request_type != request::ATTRIBUTES {
                        batch_skipped += 1;
                        return pending.is_empty();
                    }
                    let Some(entry) = pending.take(r.object) else {
                        batch_skipped += 1;
                        return pending.is_empty();
                    };
                    batch_skipped = 0;
                    let (o, (depth, parent, is_nav_fallback)) = (entry.object, entry.meta);
                    if is_nav_fallback {
                        if r.error != 0 {
                            if let Some(parent) = parent {
                                missing.push((parent, o));
                            } else {
                                cutoff.get_or_insert(WalkCutoff::Unreadable);
                            }
                            return pending.is_empty();
                        }
                        let (_, nav_kids) = tree::element(Some(o), &r.result, None, depth);
                        if !nav_kids.is_empty() {
                            used_nav_fallback.insert((o.pid, o.id));
                            for k in &nav_kids {
                                if seen.insert((k.pid, k.id)) {
                                    frontier.push_back((*k, depth + 1, Some(o)));
                                }
                            }
                            if let Some((_, stored_kids)) = parsed.get_mut(&(o.pid, o.id)) {
                                *stored_kids = nav_kids;
                            }
                        }
                        return pending.is_empty();
                    }
                    normal_pending = normal_pending.saturating_sub(1);
                    if r.error != 0 {
                        if let Some(parent) = parent {
                            missing.push((parent, o));
                        } else {
                            cutoff.get_or_insert(WalkCutoff::Unreadable);
                        }
                        return pending.is_empty();
                    }
                    let (e, kids) = tree::element(Some(o), &r.result, None, depth);
                    let pruned = depth > 0 && e.traits & prune != 0;
                    if !pruned {
                        if depth >= 40 {
                            if !kids.is_empty() {
                                cutoff.get_or_insert(WalkCutoff::DepthLimit);
                            }
                        } else if kids.is_empty() && should_fallback_nav_order(depth, &e, limit, walk_attrs) {
                            nav_fallback_frontier.push_back((o, depth, parent));
                        } else {
                            for k in &kids {
                                if seen.insert((k.pid, k.id)) {
                                    frontier.push_back((*k, depth + 1, Some(o)));
                                }
                            }
                        }
                    }
                    parsed.insert((o.pid, o.id), (e, kids));
                    pending.is_empty()
                };

                let mut done = process(first);
                // Drain any already-received replies so newly discovered children flush together
                while !done {
                    match rx.try_recv() {
                        Ok(r) => done = process(r),
                        Err(_) => break,
                    }
                }
            }

            // An attribute error alone cannot distinguish a removed child from an unreadable live one.
            // Re-read each affected parent once under the SAME lock and unified deadline.
            if cutoff.is_none() && !missing.is_empty() {
                if tokio::time::Instant::now() >= deadline {
                    cutoff = Some(WalkCutoff::Timeout);
                } else {
                    let mut recheck_pending: PendingMap<()> = PendingMap::new();
                    write_buf.clear();
                    for &(parent, _) in &missing {
                        if recheck_pending.contains(parent) {
                            continue;
                        }
                        let id = self.next_id.fetch_add(1, Ordering::Relaxed);
                        let recheck_attrs = if used_nav_fallback.contains(&(parent.pid, parent.id)) {
                            &RECHECK_CHILDREN_AND_NAV[..]
                        } else {
                            walk_attrs
                        };
                        push_attr_request(&mut write_buf, id, parent, recheck_attrs);
                        recheck_pending.insert(parent, ());
                    }
                    let count = recheck_pending.len() as u32;
                    let write_started = Instant::now();
                    let now = tokio::time::Instant::now();
                    let write_wait = WRITE_TIMEOUT + Duration::from_millis(5) * count;
                    let per_write_deadline = now + write_wait;
                    let write_deadline = per_write_deadline.min(deadline);
                    let write_budget = write_deadline.saturating_duration_since(now);
                    let wrote = match tokio::time::timeout_at(write_deadline, async {
                        send(&mut *self.writer.lock().await, &write_buf).await
                    })
                    .await
                    {
                        Ok(r) => {
                            r?;
                            true
                        }
                        Err(_) if deadline <= per_write_deadline => {
                            cutoff = Some(WalkCutoff::Timeout);
                            leave_abandoned = true;
                            false
                        }
                        Err(_) => {
                            return Err(write_stalled(self.timeout_detail(
                                TimeoutOp::Attributes,
                                TimeoutPhase::Write,
                                write_started,
                                write_budget,
                                0,
                            )));
                        }
                    };
                    if wrote {
                        let mut fresh = HashMap::new();
                        let recheck_started = Instant::now();
                        let recheck_wait = self.request_timeout + Duration::from_millis(20) * count;
                        let per_batch_deadline = tokio::time::Instant::now() + recheck_wait;
                        let recv_deadline = per_batch_deadline.min(deadline);
                        let mut recheck_skipped = 0usize;
                        while !recheck_pending.is_empty() {
                            if tokio::time::Instant::now() >= deadline {
                                cutoff = Some(WalkCutoff::Timeout);
                                leave_abandoned = true;
                                break;
                            }
                            let r = tokio::select! {
                                r = tokio::time::timeout_at(recv_deadline, rx.recv()) => match r {
                                    Ok(Some(r)) => r,
                                    Ok(None) => return Err(AxError::Closed),
                                    Err(_) if deadline <= per_batch_deadline => {
                                        cutoff = Some(WalkCutoff::Timeout);
                                        leave_abandoned = true;
                                        break;
                                    }
                                    Err(_) => {
                                        return Ok(Err(AxError::Timeout(self.timeout_detail(
                                            TimeoutOp::Attributes,
                                            TimeoutPhase::Reply,
                                            recheck_started,
                                            recheck_wait,
                                            recheck_skipped,
                                        ))));
                                    }
                                },
                                _ = closed.wait_for(|c| *c) => return Err(AxError::Closed),
                            };
                            if r.request_type != request::ATTRIBUTES {
                                recheck_skipped += 1;
                                continue;
                            }
                            let Some(entry) = recheck_pending.take(r.object) else {
                                recheck_skipped += 1;
                                continue;
                            };
                            if r.error == 0 {
                                fresh.insert(entry.object, r.result);
                            }
                        }
                        if cutoff.is_none() {
                            let all_gone = missing.iter().all(|(parent, child)| {
                                fresh.get(parent).is_some_and(|a| {
                                    let (_, kids) = tree::element(Some(*parent), a, None, 0);
                                    !kids.contains(child) && kids.iter().all(|k| seen.contains(&(k.pid, k.id)))
                                })
                            });
                            if !all_gone {
                                cutoff = Some(WalkCutoff::Unreadable);
                            }
                        }
                    }
                }
            }
            Ok(Ok(()))
        }
        .await;

        match walk_res {
            Ok(Ok(())) => {
                if !leave_abandoned {
                    flight.done();
                }
                Ok((tree::assemble_parsed(root, parsed), cutoff))
            }
            Ok(Err(e)) => {
                // Single-batch timeout leaves unanswered attributes requests in flight: abandon the session so late
                // replies cannot collide with a subsequent walk on the same objects.
                Err(e)
            }
            Err(e) => Err(e),
        }
    }

    /// The elements under `root` as [`Self::walk_report`] reads them, without the root (the `parent` indexes point
    /// into the returned list, `None` for the root's children), returning the specific [`WalkCutoff`] reason when the
    /// walk stopped early.
    ///
    /// Returns [`AxError::Protocol`] when `root` itself could not be read (`els.is_empty()` with
    /// [`WalkCutoff::Unreadable`], e.g. a stale `ObjectRef` for a restarted process), distinguishing an unreadable
    /// root from a live root whose child(ren) failed to read (where `els` still contains the root before it is
    /// stripped).
    pub async fn walk_children_report(
        &self,
        root: ObjectRef,
        limit: usize,
        budget: Duration,
        prune: u64,
    ) -> Result<(Vec<Element>, Option<WalkCutoff>)> {
        let (mut els, cutoff) = self.walk_report_attrs(root, limit + 1, budget, prune, &attr::OVERLAY).await?;
        if els.is_empty() && cutoff == Some(WalkCutoff::Unreadable) {
            return Err(AxError::Protocol(format!("unreadable root element for pid {}", root.pid)));
        }
        if !els.is_empty() {
            els.remove(0);
        }
        for e in &mut els {
            e.parent = e.parent.and_then(|p| p.checked_sub(1));
        }
        Ok((els, cutoff))
    }

    /// Tells the phone this client no longer needs accessibility (it then closes the connection)
    pub async fn close(&self) {
        self.close_within(Duration::from_secs(1)).await;
    }

    /// Like [`Self::close`], clamping the final notification write to `budget` so callers operating under an absolute
    /// deadline never stall for a full second when tearing down a slow session.
    ///
    /// Atomically marks the session abandoned before any await so [`Self::is_closed`] is immediately `true` on return
    /// (without waiting for the aborted reader task to be polled) and repeated/concurrent `close` calls never emit a
    /// duplicate teardown frame.
    pub async fn close_within(&self, budget: Duration) {
        // half a request may be on the stream: nothing more is written, the connection just goes
        if self.abandoned.swap(true, Ordering::SeqCst) || budget.is_zero() {
            self.reader.abort();
            return;
        }
        // Ensure the reader task is aborted even if `close_within` is cancelled mid-write.
        struct AbortOnDrop<'a>(&'a tokio::task::JoinHandle<()>);
        impl Drop for AbortOnDrop<'_> {
            fn drop(&mut self) {
                self.0.abort();
            }
        }
        let _abort = AbortOnDrop(&self.reader);
        let no = archive::encode_scalar(Value::Boolean(false));
        let id = self.next_id.fetch_add(1, Ordering::Relaxed);
        let msg = dtx::invocation(id, "clientNeedsAccessibility:", vec![no], false);
        let _ = tokio::time::timeout(budget.min(Duration::from_secs(1)), async {
            send(&mut *self.writer.lock().await, &msg).await
        })
        .await;
    }
}
