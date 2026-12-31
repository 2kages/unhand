//! The phone as the tools see it: one connection, opened when needed and opened again when it broke.
//!
//! Opening the screen reader only when a command needs it (`ax`) follows iphone-control (MIT).

use std::{collections::{HashMap, HashSet}, io::ErrorKind, sync::Arc, time::Duration};

use ictl_ax::{Element, ObjectRef, Session, tree::trait_bit};
use idevice::{RsdService, core_device::{AppServiceClient, CoreDeviceServiceClient, ImageFormat, IndigoHidClient, ScreenCaptureServiceClient, UniversalHidServiceClient}};
use tokio::time::timeout;

use crate::{
    apps::App,
    image,
    link::{self, Link, Result, Route, Stream},
    lock::Opener,
    screen::{Item, Screen},
};

/// The services that read and operate the phone come with Apple's developer image.
pub const NO_IMAGE: &str = "developer-image-missing";
/// The reasons that only the owner can do something about, in the app.
pub const OWNERS: [&str; 5] = [link::NOT_PAIRED, link::NO_SERVICE, link::ON_MOBILE, link::NO_TUNNEL, NO_IMAGE];

pub struct Phone {
    pub route: Route,
    /// How long to look for a way in.
    pub search: Duration,
    link: Option<Link>,
    /// Why there is no new connection, while the one there is doesn't answer.
    lost: Option<String>,
    ax: Option<Session<Stream>>,
    /// Whether a screen reader was left alone without a word: at first by a process before this one, maybe.
    astray: bool,
    pub(crate) touch: Option<UniversalHidServiceClient<Stream>>,
    pub(crate) keys: Option<IndigoHidClient<Stream>>,
    springboard: i64,
    /// Whether a process draws web pages.
    web: HashMap<i64, bool>,
    pub(crate) apps: Vec<App>,
    /// The longer side of the display in its own pixels, 0 when not known.
    pixels: f64,
    /// The last read.
    pub last: Option<Screen>,
    /// The last command, in words for the owner.
    pub did: String,
    /// What opens the phone when it is locked.
    pub opener: Option<Arc<Opener>>,
    /// Whether it was opened that way, and is to be locked again.
    pub opened: bool,
    /// The process that the last command left in front of a phone opened that way.
    pub left: Option<i64>,
}

impl Phone {
    pub fn new(route: Route) -> Self {
        Self { route, search: Duration::from_secs(20), link: None, lost: None, ax: None, astray: true, touch: None, keys: None, springboard: 0, web: HashMap::new(), apps: Vec::new(), pixels: 0.0, last: None, did: String::new(), opener: None, opened: false, left: None }
    }

    /// Lets go of the connection; the next use opens a new one.
    pub fn drop_link(&mut self) {
        self.rest();
        self.astray |= self.ax.take().is_some();
        (self.link, self.lost, self.springboard) = (None, None, 0);
        self.web.clear();
    }

    /// Lets go of finger and keyboard, not of the connection.
    pub fn rest(&mut self) {
        (self.touch, self.keys) = (None, None);
    }

    /// Lets go of the screen reader. After its first use it reads the whole screen again whenever something changes there, even
    /// with nobody connected any more, and that makes the phone hot. So it is told to stop, or else ended.
    pub async fn unread(&mut self) {
        match self.ax.take() {
            Some(ax) if !ax.is_closed() => ax.close().await,
            other => self.astray |= other.is_some(),
        }
        if self.astray && self.link.is_some() {
            self.astray = self.end_reader().await.is_err();
        }
    }

    /// Whether the connection answers now. One that has ended is let go.
    async fn alive(&mut self) -> bool {
        let Some(link) = &mut self.link else { return false };
        match timeout(Duration::from_secs(3), link.handle.connect(link.entry)).await {
            Ok(Ok(_)) => return true,
            Ok(Err(why)) if why.kind() != ErrorKind::TimedOut => self.drop_link(),
            _ => {}
        }
        false
    }

    /// Sees to it that the connection works. One that is only silent is not given up before there is a new one: while the phone
    /// goes from one network to another it can be so for some seconds, and on mobile data iOS opens no new one.
    async fn renew(&mut self) -> Result<()> {
        if self.alive().await {
            self.lost = None;
            return Ok(());
        }
        match link::connect(&self.route, self.search).await {
            Ok(link) => {
                self.drop_link();
                #[allow(irrefutable_let_patterns)] // there is another route on the Mac
                if let Route::Loopback { port, .. } = &mut self.route {
                    *port = link.port;
                }
                self.link = Some(link);
                Ok(())
            }
            Err(why) => {
                self.lost = self.link.is_some().then(|| why.clone());
                Err(why)
            }
        }
    }

    /// Whether the connection is silent, and may answer again.
    pub fn is_silent(&self) -> bool {
        self.lost.is_some()
    }

    pub async fn link(&mut self) -> Result<&mut Link> {
        if let Some(why) = &self.lost {
            return Err(why.clone());
        }
        if self.link.is_none() {
            self.renew().await?;
        }
        Ok(self.link.as_mut().expect("just opened"))
    }

    /// Opens the way to the phone and looks whether everything needed is there.
    pub async fn check(&mut self) -> Result<()> {
        let needed = [ictl_ax::SERVICE, "com.apple.coredevice.hid.universalhidservice", "com.apple.coredevice.appservice"];
        self.renew().await?;
        for again in [false, true] {
            // A connection opened before the developer image was mounted doesn't show what it brought.
            if again {
                self.drop_link();
            }
            let services = &self.link().await?.rsd.services;
            if needed.iter().all(|s| services.contains_key(*s)) {
                return Ok(());
            }
        }
        Err(NO_IMAGE.into())
    }

    pub async fn service<T: RsdService>(&mut self) -> Result<T> {
        let link = self.link().await?;
        if !link.rsd.services.contains_key(T::rsd_service_name().as_ref()) {
            return Err(NO_IMAGE.into());
        }
        link::within("service", 5, Box::pin(T::connect_rsd(&mut link.handle, &mut link.rsd))).await
    }

    pub(crate) async fn ax(&mut self) -> Result<&Session<Stream>> {
        if self.ax.as_ref().is_none_or(|s| s.is_closed()) {
            self.astray |= self.ax.take().is_some();
            let link = self.link().await?;
            let port = link.rsd.services.get(ictl_ax::SERVICE).ok_or(NO_IMAGE)?.port;
            let stream: Stream = Box::new(link::within("screen reader", 4, link.handle.connect(port)).await?);
            self.ax = Some(Session::connect(stream, Duration::from_secs(4)).await.map_err(|e| e.to_string())?);
        }
        Ok(self.ax.as_ref().expect("just opened"))
    }

    /// Process ids and the files they run.
    pub async fn processes(&mut self) -> Result<Vec<(i64, String)>> {
        let mut apps: AppServiceClient<Stream> = self.service().await?;
        let all = link::within("processes", 4, apps.list_processes()).await?;
        Ok(all.into_iter().filter_map(|p| Some((i64::from(p.pid), p.executable_url?.relative))).collect())
    }

    async fn know(&mut self, pids: &HashSet<i64>) {
        if self.springboard != 0 && pids.iter().all(|p| self.web.contains_key(p)) {
            return;
        }
        let Ok(all) = self.processes().await else { return };
        for (pid, file) in all {
            if file.ends_with("/SpringBoard.app/SpringBoard") {
                self.springboard = pid;
            } else if pids.contains(&pid) {
                self.web.insert(pid, file.contains("com.apple.WebKit.WebContent"));
            }
        }
        for pid in pids {
            self.web.entry(*pid).or_insert(false);
        }
    }

    /// The raw elements: the front app's, and what the system shows over it.
    pub async fn elements(&mut self) -> Result<(Vec<Element>, Vec<Element>, bool)> {
        self.know(&HashSet::new()).await;
        let springboard = self.springboard;
        let ax = self.ax().await?;
        let words = |e: ictl_ax::AxError| e.to_string();
        let front = ax.frontmost_app_within(Duration::from_secs(3)).await.map_err(words)?;
        let (app, cut) = ax.walk_report(front, 400, Duration::from_secs(5), 0).await.map_err(words)?;
        if app.is_empty() {
            return Err(format!("nothing read of process {} (SpringBoard is {springboard})", front.pid));
        }
        let mut over = Vec::new();
        if springboard != 0 && front.pid != springboard {
            let system: ObjectRef = ax.app_object_within(springboard, Duration::from_secs(2)).await.map_err(words)?;
            over = ax.walk_report(system, 80, Duration::from_secs(2), trait_bit::STATUS_BAR).await.map_err(words)?.0;
        }
        Ok((app, over, cut.is_none()))
    }

    /// The screen now. The phone's screen reader can hang: then it is opened again, and at last started again.
    pub async fn read(&mut self) -> Result<Screen> {
        let mut tries = 0;
        loop {
            match self.look().await {
                Ok(screen) => {
                    self.last = Some(screen.clone());
                    return Ok(screen);
                }
                Err(why) if tries == 2 || OWNERS.contains(&why.as_str()) => return Err(why),
                Err(_) => {}
            }
            tries += 1;
            self.astray |= self.ax.take().is_some();
            if tries == 2 {
                if self.end_reader().await.is_ok() {
                    tokio::time::sleep(Duration::from_secs(1)).await;
                } else {
                    let _ = self.renew().await; // the next look says why
                }
            }
        }
    }

    /// The process whose app is in front.
    pub async fn front(&mut self) -> Result<i64> {
        self.know(&HashSet::new()).await;
        let front = self.ax().await?.frontmost_app_within(Duration::from_secs(3)).await;
        front.map(|f| f.pid).map_err(|e| e.to_string())
    }

    pub fn is_springboard(&self, pid: i64) -> bool {
        pid != 0 && pid == self.springboard
    }

    pub(crate) async fn end(&mut self, pid: i64) -> Result<()> {
        let mut apps: AppServiceClient<Stream> = self.service().await?;
        link::within("signal", 3, apps.send_signal(pid as _, 9)).await.map(drop)
    }

    /// iOS starts it again when it is asked for.
    async fn end_reader(&mut self) -> Result<()> {
        let reader = self.processes().await?.into_iter().find(|(_, file)| file.ends_with("/axauditd"));
        match reader {
            Some((pid, _)) => self.end(pid).await,
            None => Ok(()),
        }
    }

    /// What the system itself shows, without asking the app below: it may be waiting for the answer to a question.
    pub async fn system(&mut self) -> Result<Vec<Item>> {
        self.know(&HashSet::new()).await;
        let springboard = self.springboard;
        let ax = self.ax().await?;
        let words = |e: ictl_ax::AxError| e.to_string();
        let board = ax.app_object_within(springboard, Duration::from_secs(2)).await.map_err(words)?;
        let all = ax.walk_report(board, 80, Duration::from_secs(2), trait_bit::STATUS_BAR).await.map_err(words)?.0;
        Ok(Screen::of(&all[..all.len().min(1)], &all, &HashSet::new(), 1.0, true).items)
    }

    async fn look(&mut self) -> Result<Screen> {
        let (app, over, complete) = self.elements().await?;
        let front = app.first().map_or(0, Element::pid);
        let foreign: HashSet<i64> = app.iter().map(Element::pid).filter(|p| *p != front).collect();
        if !foreign.is_empty() {
            self.know(&foreign).await;
        }
        let web = foreign.into_iter().filter(|p| self.web.get(p) == Some(&true)).collect();
        if self.pixels == 0.0 {
            self.pixels = self.display().await.unwrap_or_default();
        }
        let long = app[0].frame.map_or(0.0, |f| f.2.max(f.3));
        let dots = if self.pixels > 0.0 && long > 0.0 { self.pixels / long } else { 3.0 };
        Ok(Screen::of(&app, &over, &web, dots, complete))
    }

    async fn display(&mut self) -> Result<f64> {
        let link = self.link().await?;
        let port = link.rsd.services.get("com.apple.coredevice.deviceinfo").ok_or(NO_IMAGE)?.port;
        let stream: Stream = Box::new(link::within("display", 3, link.handle.connect(port)).await?);
        let mut service = link::within("display", 3, CoreDeviceServiceClient::new(stream)).await?;
        let told = link::within("display", 3, service.invoke("com.apple.coredevice.feature.getdisplayinfo", None)).await?;
        let displays = told.as_dictionary().and_then(|d| d.get("displays")).and_then(|d| d.as_array()).ok_or("no displays")?;
        let own = |d: &&plist::Dictionary| d.get("external").and_then(|v| v.as_boolean()) != Some(true);
        let size = displays.iter().filter_map(|d| d.as_dictionary()).find(own).and_then(|d| d.get("nativeSize")).and_then(|s| s.as_array());
        let sides = size.into_iter().flatten().filter_map(|v| v.as_real().or(v.as_unsigned_integer().map(|n| n as f64)));
        sides.reduce(f64::max).ok_or_else(|| "no size".into())
    }

    /// The screen as a JPEG, with its width and height.
    pub async fn picture(&mut self) -> Result<(Vec<u8>, u32, u32)> {
        let mut camera: ScreenCaptureServiceClient<Stream> = self.service().await?;
        let png = link::within("screenshot", 20, camera.take_screenshot(None, ImageFormat::Png)).await?;
        drop(camera);
        image::shrink(&png)
    }
}

#[cfg(test)]
mod tests {
    use std::net::Ipv4Addr;

    use idevice::{rsd::RsdHandshake, tcp::{adapter::Adapter, packets::{Ipv4Packet, ProtocolNumber, TcpFlags, TcpPacket}}};
    use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream};

    use super::*;

    const OWN: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 2);
    const PEER: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 1);

    /// Lets in everybody who wants to connect.
    async fn answer(phone: &mut DuplexStream) {
        loop {
            let mut head = [0; 20];
            phone.read_exact(&mut head).await.unwrap();
            let mut rest = vec![0; usize::from(u16::from_be_bytes([head[2], head[3]])) - 20];
            phone.read_exact(&mut rest).await.unwrap();
            let asked = TcpPacket::parse(&rest).unwrap();
            if asked.flags.syn {
                let (to, seq) = (asked.source_port, asked.sequence_number.wrapping_add(1));
                let yes = TcpPacket::create(PEER.into(), OWN.into(), asked.destination_port, to, 5000, seq, TcpFlags::from_byte(0x12), 60000, &[], &[]);
                phone.write_all(&Ipv4Packet::create(PEER, OWN, ProtocolNumber::Tcp, 64, &yes)).await.unwrap();
            }
        }
    }

    /// The phone leaves its Wi-Fi: the connection is silent for a while, and no new one can be had.
    #[tokio::test(start_paused = true)]
    async fn keeps_a_silent_connection() {
        let (own, mut other) = tokio::io::duplex(1 << 16);
        let mut phone = Phone::new(Route::Loopback { pairing: Vec::new(), port: 0 });
        let handle = Adapter::new(Box::new(own), OWN.into(), PEER.into()).to_async_handle();
        let rsd = RsdHandshake { services: HashMap::new(), protocol_version: 0, properties: HashMap::new(), uuid: String::new() };
        phone.link = Some(Link { handle, rsd, entry: 80, port: 0 });

        assert_eq!(phone.renew().await, Err(link::NOT_PAIRED.into()), "as the new one failed");
        assert!(phone.link.is_some() && phone.is_silent());
        assert_eq!(phone.link().await.err(), Some(link::NOT_PAIRED.into()), "a command hears at once why it can't run");

        let found = tokio::select! { found = phone.renew() => found, () = answer(&mut other) => unreachable!() };
        assert_eq!(found, Ok(()), "it answers again");
        assert!(phone.link().await.is_ok() && !phone.is_silent());

        drop(other);
        assert!(phone.renew().await.is_err());
        assert!(phone.link.is_none() && !phone.is_silent(), "it has ended, so there is nothing to wait for");
    }
}
