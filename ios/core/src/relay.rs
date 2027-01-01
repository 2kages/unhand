//! The line to the relay (`relay/`), where AIs call. The phone holds it open, so it needs no address of its own.

use std::{
    collections::VecDeque,
    sync::{Arc, Mutex},
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use base64::{Engine, engine::general_purpose::STANDARD};
use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use tokio::{
    net::TcpStream,
    sync::{Notify, mpsc::{self, UnboundedReceiver, UnboundedSender}, watch},
    time::{Instant, sleep, sleep_until, timeout},
};
use tokio_tungstenite::{
    MaybeTlsStream, WebSocketStream, connect_async,
    tungstenite::{Message, client::IntoClientRequest, protocol::{CloseFrame, frame::coding::CloseCode}},
};

use crate::{history::{self, History}, link::{ON_MOBILE, Result, Route}, lock::Opener, phone::Phone, tools::{self, Reply}};

const PING: Duration = Duration::from_secs(25);
/// How long a private page stays so without a new word from the app.
const PRIVATE: Duration = Duration::from_secs(4);
const PONG: Duration = Duration::from_secs(10);
/// So long after the last command finger and keyboard are let go.
const REST: Duration = Duration::from_secs(60);
/// Tells the relay that the owner switched this off, and that it need not wait for the phone to come back.
const OFF: u16 = 4001;

/// Who this phone is to the relay: random values made by the app.
#[derive(Clone, PartialEq)]
pub struct Account {
    /// Such as `wss://relay.example.com`.
    pub relay: String,
    pub id: String,
    /// Proves that this is the phone with that id.
    pub secret: String,
    /// The part of the MCP address that only the owner and their AI know.
    pub key: String,
    /// Which build of the app calls in, such as `1.0+45`.
    pub version: String,
}

impl Account {
    /// The address the owner gives to an AI.
    pub fn address(&self) -> String {
        format!("{}/mcp/{}{}", self.relay.replacen("ws", "http", 1), self.id, self.key)
    }
}

/// What the phone is connected to.
#[derive(Clone, Copy, PartialEq)]
pub enum Network {
    None,
    Wifi,
    Mobile,
}

/// A command. `from`: who calls.
struct Job {
    /// The relay's name for it. None: the owner's own. No AI asked for that one, so its answer, with what is on the screen,
    /// never leaves the phone.
    id: Option<String>,
    tool: String,
    args: Value,
    from: Value,
    end: Instant,
}

struct State {
    /// Whether the relay can reach this phone; if not, why.
    relay: Result<()>,
    /// Whether the phone lets itself be operated; None: not looked yet.
    phone: Option<Result<()>>,
    /// How many commands were done, and whether there is one right now.
    calls: u64,
    /// How often an AI connected to the address. An older relay doesn't tell, and it can get lost.
    hellos: u64,
    busy: bool,
    /// When the last one was done, or else this started.
    used: SystemTime,
    network: Network,
    /// Which of the apps the owner's app asked about are there; None: not looked.
    apps: Option<Vec<String>>,
    /// When the relay was last heard of. The clock on the wall: others stand still while the phone sleeps.
    heard: SystemTime,
}

pub struct Line {
    account: Mutex<Account>,
    /// Whether the owner lets AIs call in.
    open: watch::Sender<bool>,
    state: Mutex<State>,
    kick: Notify,
    /// Look whether the phone can be reached. However often that is asked for meanwhile, it is done once more.
    look: Notify,
    jobs: UnboundedSender<Job>,
    /// What goes to the relay: the id of a command with its answer.
    answers: UnboundedSender<(String, String)>,
    pub opener: Arc<Opener>,
    /// The apps to look for once the phone can be reached.
    wanted: Mutex<Option<Vec<String>>>,
    /// Until when the owner types something that no AI may see. The app says so again and again, so that it ends with the app.
    private: watch::Sender<Instant>,
}

type Socket = WebSocketStream<MaybeTlsStream<TcpStream>>;
/// Commands taken lately, with the answer once there is one. The relay asks again after a break in the connection, and
/// nothing may be done twice.
type Taken = VecDeque<(String, Option<String>)>;

impl Line {
    /// Starts to answer calls, on a thread of its own. `open`: as in [`Line::let_in`].
    pub fn start(account: Account, route: Route, history: History, network: Network, open: bool, opener: Opener) -> std::io::Result<Arc<Self>> {
        let (jobs, todo) = mpsc::unbounded_channel();
        let (answers, done) = mpsc::unbounded_channel();
        let state = State { relay: Err("connecting".into()), phone: None, calls: 0, hellos: 0, busy: false, used: SystemTime::now(), network, apps: None, heard: UNIX_EPOCH };
        let line = Arc::new(Self { account: Mutex::new(account), open: watch::Sender::new(open), state: Mutex::new(state), kick: Notify::new(), look: Notify::new(), jobs, answers, opener: Arc::new(opener), private: watch::Sender::new(Instant::now()), wanted: Mutex::default() });
        line.look.notify_one();
        let own = line.clone();
        let mut phone = Phone::new(route);
        phone.opener = Some(line.opener.clone());
        thread(move || async move { tokio::join!(own.work(phone, history, todo), own.talk(done)) })?;
        Ok(line)
    }

    /// The phone woke up, or `network` may be another one: look at once whether both connections still work.
    pub fn moved(&self, network: Option<Network>) {
        let mut state = self.state.lock().unwrap();
        state.network = network.unwrap_or(state.network);
        self.look.notify_one();
        // A phone that lies there wakes every few seconds; a word to the relay each time would cost battery.
        if network.is_some() || state.heard.elapsed().is_ok_and(|t| t > PING) {
            self.kick.notify_one();
        }
    }

    /// The owner wants to talk with an AI. The relay has no part in it, but in the history it stands with the rest.
    pub fn siri(&self) {
        let from = json!({ "client": "Siri", "session": "siri", "lasting": false });
        let end = Instant::now() + REST;
        let _ = self.jobs.send(Job { id: None, tool: tools::TALK.into(), args: Value::Null, from, end });
    }

    /// Lets AIs call in, or not: then they hear so at once, and what they have asked for stops. The way to the phone stays
    /// open either way, as a new one can't be had everywhere.
    pub fn let_in(&self, open: bool) {
        if self.open.send_replace(open) != open {
            self.kick.notify_one();
        }
    }

    /// Looks once which of these apps, by their ids, are on the phone. The status says so then, to nobody but the owner's app.
    pub fn find_apps(&self, ids: Vec<String>) {
        *self.wanted.lock().unwrap() = Some(ids);
        self.look.notify_one();
    }

    /// The owner is about to type the passcode: nothing runs for a moment, and what runs already stops.
    pub fn keep_private(&self) {
        self.private.send_replace(Instant::now() + PRIVATE);
    }

    async fn is_private(&self) {
        let _ = self.private.subscribe().wait_for(|until| *until > Instant::now()).await;
    }

    async fn turned(&self, open: bool) {
        let _ = self.open.subscribe().wait_for(|now| *now == open).await;
    }

    /// Another key: the old address stops working.
    pub fn change(&self, account: Account) {
        *self.account.lock().unwrap() = account;
        self.kick.notify_one();
    }

    /// The owner switched everything off. AIs hear so at once, and the phone is left in peace; that may take a second. This is
    /// the end of the line; the process ends after it.
    pub fn close(&self) {
        self.let_in(false);
        let end = Instant::now() + Duration::from_secs(1);
        let pending = || {
            let state = self.state.lock().unwrap();
            state.relay.is_ok() || state.busy
        };
        while pending() && Instant::now() < end {
            std::thread::sleep(Duration::from_millis(10));
        }
    }

    /// How long there has been no command.
    pub fn idle(&self) -> Duration {
        let state = self.state.lock().unwrap();
        if state.busy { Duration::ZERO } else { state.used.elapsed().unwrap_or_default() }
    }

    /// For the app's screen.
    pub fn status(&self) -> Value {
        let state = self.state.lock().unwrap();
        let word = |r: &Result<()>| r.as_ref().err().cloned().unwrap_or_else(|| "ready".into());
        let network = match state.network {
            Network::None => "none",
            Network::Wifi => "wifi",
            Network::Mobile => "mobile",
        };
        json!({ "relay": word(&state.relay), "phone": state.phone.as_ref().map_or("checking".into(), word), "calls": state.calls, "hellos": state.hellos, "network": network, "unlock": self.opener.state(), "apps": state.apps })
    }

    /// One command after the other: the phone has one screen.
    async fn work(&self, mut phone: Phone, history: History, mut todo: UnboundedReceiver<Job>) {
        // When to look again for a way to the phone, and when to let its services rest.
        let (mut again, mut rest) = (None, None);
        // How often in vain, on this network.
        let (mut tries, mut on) = (0, Network::None);
        let mut last = Value::Null;
        loop {
            let job = tokio::select! {
                biased; // looks first, as a command needs a connection that works
                _ = self.look.notified() => None,
                job = todo.recv() => job,
                _ = until(again) => None,
                _ = until(rest) => {
                    // No AI has used it for a while: what was opened for one is closed again. Not if another app is surely in
                    // front by now: then its owner has taken it up.
                    if std::mem::take(&mut phone.opened) && phone.is_locked().await != Ok(true) {
                        if phone.left_alone().await {
                            let _ = phone.lock().await;
                        }
                        phone.unread().await;
                    }
                    phone.rest();
                    rest = None;
                    continue;
                }
            };
            let network = self.state.lock().unwrap().network;
            // Without a network it is tried often: see `pause`.
            phone.search = Duration::from_secs(if network == Network::None { 1 } else { 20 });
            let Some(Job { id, tool, args, from, end }) = job else {
                let found = phone.check().await;
                let wanted = self.wanted.lock().unwrap().clone();
                if let (Ok(()), Some(ids)) = (&found, wanted)
                    && phone.load_apps().await.is_ok()
                {
                    self.state.lock().unwrap().apps = Some(phone.installed(ids));
                    *self.wanted.lock().unwrap() = None;
                }
                phone.unread().await;
                tries = if found.is_ok() || network != on { 0 } else { tries };
                on = network;
                again = match &found {
                    Ok(()) => None,
                    // Until the phone is on another one, or else the connection from before answers again.
                    Err(why) if why == ON_MOBILE && network == Network::Mobile && !phone.is_silent() => None,
                    Err(_) => {
                        tries += 1;
                        Some(Instant::now() + pause(network, tries))
                    }
                };
                // It mostly answers again after some seconds. Until then there is nothing for the owner to do.
                let is_moving = phone.is_silent() && network != Network::Wifi && tries < 4;
                self.state.lock().unwrap().phone = if is_moving { None } else { Some(found) };
                continue;
            };
            self.state.lock().unwrap().busy = true;
            let (at, start) = (SystemTime::now(), Instant::now());
            phone.did = tools::describe(&tool, &args);
            // What one conversation was shown is not what another one counts in. Those that don't name themselves may
            // come with another connection each time, so they are told apart by the client.
            let who = if from["lasting"] == true { &from["session"] } else { &from["client"] };
            if last != *who {
                (phone.last, last) = (None, who.clone());
            }
            // The AI may have given up on it, and be doing something else by now.
            let reply = if start > end {
                Reply::failed("not run, because it had to wait too long.")
            } else {
                tokio::select! {
                    biased;
                    _ = self.turned(false) => {
                        phone.rest(); // lifts a finger that is still down
                        Reply::failed("stopped, because the user has just turned off \"MCP on\" or \"Allow control\", or closed the Unhand app.")
                    }
                    _ = self.is_private() => {
                        phone.rest();
                        Reply::failed("not done, because the user is typing something private in the Unhand app. Try again in a minute.")
                    }
                    reply = tools::call(&mut phone, &tool, &args) => reply,
                }
            };
            // Who is in front now is not the owner's doing. After a failure it may still change.
            phone.left = if phone.opened && !reply.error { phone.front().await.ok() } else { None };
            phone.unread().await;
            rest = Some(Instant::now() + REST);
            if reply.error {
                again = Some(Instant::now());
            }
            if let Some(id) = id {
                let _ = self.answers.send((id.clone(), answer(&id, &from, &reply)));
            }
            let call = history::call(&tool, &args, &phone.did, start.elapsed(), reply.error, &reply.text);
            if let Err(why) = history.add(&from, at, call, reply.image.as_deref()) {
                eprintln!("history: {why}");
            }
            let mut state = self.state.lock().unwrap();
            state.calls += 1;
            (state.busy, state.used) = (false, SystemTime::now());
        }
    }

    async fn talk(&self, mut done: UnboundedReceiver<(String, String)>) {
        let mut taken = Taken::new();
        let mut pause = 1;
        loop {
            if !*self.open.borrow() {
                self.state.lock().unwrap().relay = Err("off".into());
                self.turned(true).await;
            }
            let start = Instant::now();
            let account = self.account.lock().unwrap().clone();
            let why = match call_in(&account).await {
                Ok(socket) => {
                    self.state.lock().unwrap().relay = Ok(());
                    self.listen(&account, socket, &mut taken, &mut done).await
                }
                Err(why) => why,
            };
            self.state.lock().unwrap().relay = Err(why);
            if start.elapsed() > Duration::from_secs(60) {
                pause = 1;
            }
            tokio::select! {
                _ = sleep(Duration::from_secs(pause)) => pause = (pause * 2).min(60),
                _ = self.kick.notified() => pause = 1,
            }
        }
    }

    /// Until the connection breaks; the answer is why.
    async fn listen(&self, account: &Account, mut socket: Socket, taken: &mut Taken, done: &mut UnboundedReceiver<(String, String)>) -> String {
        let mut ping = Instant::now() + PING;
        let mut pong: Option<Instant> = None;
        // Done while there was no line. The relay asks again for what it still waits for; the rest nobody wants any more.
        while let Ok((id, answer)) = done.try_recv() {
            keep(taken, &id, &answer);
        }
        let off = || Some(CloseFrame { code: CloseCode::from(OFF), reason: "off".into() });
        loop {
            let say = tokio::select! {
                message = socket.next() => {
                    self.state.lock().unwrap().heard = SystemTime::now();
                    match message {
                        Some(Ok(Message::Text(text))) if text.as_str() == "pong" => {
                            (ping, pong) = (Instant::now() + PING, None);
                            None
                        }
                        Some(Ok(Message::Text(text))) => self.take(taken, &text),
                        Some(Ok(Message::Close(_))) | None => return "closed".into(),
                        Some(Ok(_)) => None,
                        Some(Err(e)) => return e.to_string(),
                    }
                }
                Some((id, answer)) = done.recv() => {
                    keep(taken, &id, &answer);
                    Some(answer)
                }
                _ = sleep_until(pong.unwrap_or(ping)) => {
                    if pong.is_some() {
                        return "no answer".into();
                    }
                    pong = Some(Instant::now() + PONG);
                    Some("ping".into())
                }
                _ = self.turned(false) => {
                    let _ = socket.close(off()).await;
                    return "off".into();
                }
                _ = self.kick.notified() => {
                    if *self.account.lock().unwrap() != *account {
                        return "connecting".into();
                    }
                    pong = Some(Instant::now() + PONG / 2);
                    Some("ping".into())
                }
            };
            if let Some(say) = say {
                match timeout(Duration::from_secs(30), socket.send(Message::text(say))).await {
                    Ok(Ok(())) => {}
                    Ok(Err(e)) => return e.to_string(),
                    Err(_) => return "too slow".into(),
                }
            }
        }
    }

    /// Passes a command on. The answer, where there is one at once: for a command that is finished already.
    fn take(&self, taken: &mut Taken, message: &str) -> Option<String> {
        let mut message: Value = serde_json::from_str(message).ok()?;
        if message["hello"].is_object() {
            self.state.lock().unwrap().hellos += 1;
            return None;
        }
        let id = message["id"].as_str()?.to_string();
        if let Some((_, answer)) = taken.iter().find(|t| t.0 == id) {
            return answer.clone();
        }
        taken.push_back((id.clone(), None));
        if taken.len() > 16 {
            taken.pop_front();
        }
        let left = Duration::from_millis(message["left"].as_u64().unwrap_or(0));
        let _ = self.jobs.send(Job { id: Some(id), tool: message["tool"].as_str()?.into(), args: message["args"].take(), from: message["from"].take(), end: Instant::now() + left });
        None
    }
}

fn keep(taken: &mut Taken, id: &str, answer: &str) {
    if let Some(entry) = taken.iter_mut().find(|t| t.0 == id) {
        entry.1 = Some(answer.into());
    }
}

/// What the relay gets for a command.
fn answer(id: &str, from: &Value, reply: &Reply) -> String {
    // The app's own test calls the address like an AI (`AddressCall.swift`), but without a connection that has a name. It
    // only needs to know whether that worked, and if not, why: the first line. The screen stands in those after it.
    let is_test = from["client"] == "Unhand" && from["session"] == "Unhand";
    let text = match is_test {
        true if reply.error => reply.text.lines().next().unwrap_or_default(),
        true => "Done.",
        false => &reply.text,
    };
    let image = reply.image.as_ref().filter(|_| !is_test).map(|i| STANDARD.encode(i));
    json!({ "id": id, "text": text, "image": image, "error": reply.error }).to_string()
}

/// Runs `work` on a new thread. The phone's protocols need a large stack.
pub fn thread<F: Future>(work: impl FnOnce() -> F + Send + 'static) -> std::io::Result<()> {
    let runtime = tokio::runtime::Builder::new_current_thread().enable_all().build()?;
    std::thread::Builder::new().stack_size(8 << 20).spawn(move || { runtime.block_on(work()); })?;
    Ok(())
}

/// How long to wait before trying again to get in, after so many tries in vain.
fn pause(network: Network, tries: u32) -> Duration {
    match network {
        // The owner may have switched on Airplane Mode for this, and is waiting.
        Network::None if tries < 200 => Duration::from_millis(150),
        _ => Duration::from_millis(500 << tries.min(9)),
    }
}

async fn until(moment: Option<Instant>) {
    match moment {
        Some(moment) => sleep_until(moment).await,
        None => std::future::pending().await,
    }
}

async fn call_in(account: &Account) -> Result<Socket> {
    let mut request = format!("{}/phone/{}", account.relay, account.id).into_client_request().map_err(|e| e.to_string())?;
    let key: String = ring::digest::digest(&ring::digest::SHA256, account.key.as_bytes()).as_ref().iter().map(|b| format!("{b:02x}")).collect();
    for (name, value) in [("Authorization", format!("Bearer {}", account.secret)), ("X-Address-Key", key), ("X-Platform", "ios".into()), ("X-App-Version", account.version.clone()), ("X-Hello", "1".into())] {
        request.headers_mut().insert(name, value.parse().map_err(|_| "bad account")?);
    }
    match timeout(Duration::from_secs(15), connect_async(request)).await {
        Ok(Ok((socket, _))) => Ok(socket),
        Ok(Err(e)) => Err(e.to_string()),
        Err(_) => Err("no answer".into()),
    }
}

#[cfg(test)]
mod tests {
    use tokio::{io::{AsyncReadExt, AsyncWriteExt}, net::TcpListener};

    use super::*;

    #[tokio::test]
    async fn says_who_calls_in() {
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let account = Account { relay: format!("ws://{}", relay.local_addr().unwrap()), id: "me".into(), secret: "s".into(), key: "k".into(), version: "1.0+45".into() };
        assert_eq!(account.address(), format!("http://{}/mcp/mek", relay.local_addr().unwrap()));
        let heard = async {
            let (mut stream, _) = relay.accept().await.unwrap();
            let mut request = [0; 2048];
            let n = stream.read(&mut request).await.unwrap();
            stream.write_all(b"HTTP/1.1 400 Bad Request\r\nContent-Length: 0\r\n\r\n").await.unwrap();
            String::from_utf8_lossy(&request[..n]).to_lowercase()
        };
        let (answer, request) = tokio::join!(call_in(&account), heard);
        assert!(answer.is_err());
        assert!(request.starts_with("get /phone/me "));
        // SHA-256 of "k"
        for line in ["authorization: bearer s", "x-address-key: 8254c329a92850f6d539dd376f4816ee2764517da5e0235514af433164480d7a", "x-platform: ios", "x-app-version: 1.0+45", "x-hello: 1"] { // gitleaks:allow
            assert!(request.contains(&format!("{line}\r\n")), "{line} not in {request}");
        }
    }

    /// A line that nobody listens on, what it would do, and what it would say to the relay.
    fn line() -> (Line, UnboundedReceiver<Job>, UnboundedReceiver<(String, String)>) {
        let account = Account { relay: "ws://x".into(), id: "me".into(), secret: "s".into(), key: "k".into(), version: "1".into() };
        let (jobs, todo) = mpsc::unbounded_channel();
        let (answers, done) = mpsc::unbounded_channel();
        let state = State { relay: Ok(()), phone: None, calls: 0, hellos: 0, busy: false, used: SystemTime::now(), network: Network::Wifi, apps: None, heard: UNIX_EPOCH };
        let line = Line { account: Mutex::new(account), open: watch::Sender::new(true), state: Mutex::new(state), kick: Notify::new(), look: Notify::new(), jobs, answers, opener: Arc::new(Opener::new(None, std::env::temp_dir().join("unhand-no-mark"))), private: watch::Sender::new(Instant::now()), wanted: Mutex::default() };
        (line, todo, done)
    }

    /// Nothing starts while the owner types, what runs stops, and it is over when the app says no more.
    #[tokio::test(start_paused = true)]
    async fn holds_back_while_the_owner_types() {
        let (line, _todo, _done) = line();
        let soon = Duration::from_millis(100);
        assert!(tokio::time::timeout(soon, line.is_private()).await.is_err());
        let ((), stopped) = tokio::join!(async { sleep(soon).await; line.keep_private() }, tokio::time::timeout(PRIVATE, line.is_private()));
        assert!(stopped.is_ok(), "a command that runs hears of it");
        assert!(tokio::time::timeout(soon, line.is_private()).await.is_ok(), "a new one as well");
        sleep(PRIVATE).await;
        assert!(tokio::time::timeout(soon, line.is_private()).await.is_err());
    }

    #[test]
    fn counts_the_ais_that_connect() {
        let (line, mut todo, _done) = line();
        let mut taken = Taken::new();
        for _ in 0..2 {
            assert_eq!(line.take(&mut taken, r#"{"hello":{"client":"Claude"}}"#), None);
        }
        assert_eq!((line.status()["hellos"].as_u64(), line.status()["calls"].as_u64()), (Some(2), Some(0)));
        assert!(taken.is_empty() && todo.try_recv().is_err(), "a hello is not a command");
    }

    /// A relay for a test: what the phone that calls in says to it, and how to say something to the phone.
    async fn answered(relay: &TcpListener) -> WebSocketStream<TcpStream> {
        tokio_tungstenite::accept_async(relay.accept().await.unwrap().0).await.unwrap()
    }

    /// The id of the next answer the phone sends.
    async fn next_id(phone: &mut WebSocketStream<TcpStream>) -> Value {
        loop {
            let said = timeout(Duration::from_secs(20), phone.next()).await.unwrap().unwrap().unwrap();
            if let Ok(answer) = serde_json::from_str::<Value>(said.to_text().unwrap()) {
                return answer["id"].clone();
            }
        }
    }

    fn ask(id: &str) -> Message {
        Message::text(json!({ "id": id, "tool": "phone_read", "args": {}, "from": { "client": "ChatGPT" }, "left": 20_000 }).to_string())
    }

    /// Without a phone to operate, but all the way from the owner's "Siri, AI" to the relay.
    #[tokio::test]
    async fn what_no_ai_asked_for_stays_on_the_phone() {
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let account = Account { relay: format!("ws://{}", relay.local_addr().unwrap()), id: "me".into(), secret: "s".into(), key: "k".into(), version: "1".into() };
        let place = std::env::temp_dir().join(format!("phonecore-siri-{}", std::process::id()));
        let route = Route::Loopback { pairing: Vec::new(), port: 0 };
        let line = Line::start(account, route, History(place.join("history")), Network::None, true, Opener::new(None, place.join("no-mark"))).unwrap();
        let mut phone = answered(&relay).await;
        line.siri();
        // One command after the other: an answer to the owner's would come first.
        phone.send(ask("an AI's")).await.unwrap();
        assert_eq!(next_id(&mut phone).await, "an AI's");
        assert_eq!(std::fs::read_dir(place.join("history")).unwrap().count(), 2, "both stand in the history of the phone");
        let _ = std::fs::remove_dir_all(place);
    }

    /// The app's own test hears whether it worked, and nothing of the screen. An AI gets all of it, whatever its name.
    #[test]
    fn the_apps_own_test_gets_no_screen() {
        let said = |client: &str, session: &str, error: bool| {
            let text = if error { "ERROR: \"Tap\" is not on the screen.\nApp: Mail\n[0] \"Dear\"" } else { "App: Mail\n[0] \"Dear\"" };
            let reply = Reply { text: text.into(), image: Some(vec![1]), error };
            let all: Value = serde_json::from_str(&answer("7", &json!({ "client": client, "session": session }), &reply)).unwrap();
            assert_eq!((all["id"].as_str(), all["error"].as_bool()), (Some("7"), Some(error)));
            (all["text"].as_str().unwrap().to_string(), all["image"].is_string())
        };
        assert_eq!(said("Unhand", "Unhand", false), ("Done.".into(), false));
        assert_eq!(said("Unhand", "Unhand", true), ("ERROR: \"Tap\" is not on the screen.".into(), false));
        assert_eq!(said("Unhand", "Unhand~1", false), ("App: Mail\n[0] \"Dear\"".into(), true));
        assert_eq!(said("ChatGPT", "ChatGPT", false), ("App: Mail\n[0] \"Dear\"".into(), true));
    }

    /// What was done while the line was down goes out only if the relay still asks for it.
    #[tokio::test]
    async fn an_answer_nobody_waits_for_stays_on_the_phone() {
        let relay = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let account = Account { relay: format!("ws://{}", relay.local_addr().unwrap()), id: "me".into(), secret: "s".into(), key: "k".into(), version: "1".into() };
        let (line, _todo, mut done) = line();
        *line.account.lock().unwrap() = account.clone();
        let mut taken = Taken::from([("given up".into(), None), ("waited for".into(), None)]);
        for id in ["given up", "waited for"] {
            line.answers.send((id.into(), json!({ "id": id, "text": "a screen" }).to_string())).unwrap();
        }
        let (socket, mut phone) = tokio::join!(call_in(&account), answered(&relay));
        let hears = async {
            phone.send(ask("waited for")).await.unwrap();
            assert_eq!(next_id(&mut phone).await, "waited for");
            phone.send(ask("waited for")).await.unwrap();
            assert_eq!(next_id(&mut phone).await, "waited for");
            phone.close(None).await.unwrap();
        };
        tokio::join!(line.listen(&account, socket.unwrap(), &mut taken, &mut done), hears);
    }
}
