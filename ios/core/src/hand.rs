//! What a finger and a keyboard do.
//!
//! That the question about a paste comes from `dtpasteboardd` was learned from iphone-control (MIT).

use std::time::{Duration, Instant};

use ictl_ax::tree::{attr, trait_bit};
use idevice::{
    core_device::{ButtonState, DataInclusionPolicy, GENERAL_PASTEBOARD, IndigoHidClient, PasteboardServiceClient, TouchscreenContact, UniversalHidServiceClient},
    springboardservices::{InterfaceOrientation, SpringBoardServicesClient},
};
use tokio::time::sleep;
use unicode_normalization::UnicodeNormalization;

use crate::{
    link::{self, Result, Stream},
    phone::Phone,
    screen::{Item, Screen},
};

const COMMAND: u64 = 0xE3;
const KEY_A: u64 = 0x04;
const KEY_V: u64 = 0x19;
const RETURN: u64 = 0x28;
const DELETE: u64 = 0x2A;
const SPACE: u64 = 0x2C;
const RIGHT: u64 = 0x4F;
const LEFT: u64 = 0x50;
const DOWN: u64 = 0x51;
/// The phone's own buttons, on the consumer page.
const HOME: u64 = 0x40;
const LOCK: u64 = 0x30;
const LOUDER: u64 = 0xE9;
const QUIETER: u64 = 0xEA;

fn ms(n: u64) -> Duration {
    Duration::from_millis(n)
}

/// Where the fingers are, in points, and for how long before the next step. No finger: all are lifted.
type Path = Vec<(Vec<(f64, f64)>, Duration)>;

/// One finger from one place to another, slowing down to a stop, so that a list doesn't roll on after it.
fn slide(from: (f64, f64), to: (f64, f64), time: u64) -> Path {
    let steps = (time / 12).max(4);
    let mut path: Path = (0..=steps)
        .map(|i| {
            let left = 1.0 - i as f64 / steps as f64;
            let done = 1.0 - left * left;
            (vec![(from.0 + (to.0 - from.0) * done, from.1 + (to.1 - from.1) * done)], ms(12))
        })
        .collect();
    path.push((vec![to], ms(90)));
    path
}

impl Phone {
    /// The size of the screen the phone shows now, in points.
    fn size(&self) -> Result<(f64, f64)> {
        self.last.as_ref().map(|s| s.size).filter(|s| s.0 > 0.0 && s.1 > 0.0).ok_or_else(|| "screen size not known".into())
    }

    /// Touches count from the corner of the phone held upright, also while an app lies on its side.
    async fn upright(&mut self) -> Result<impl Fn((f64, f64)) -> (u16, u16) + use<>> {
        let (w, h) = self.size()?;
        let mut left = false;
        if w > h {
            let mut board: SpringBoardServicesClient = self.service().await?;
            left = matches!(link::within("orientation", 3, board.get_interface_orientation()).await?, InterfaceOrientation::LandscapeLeft);
        }
        Ok(move |(x, y): (f64, f64)| {
            let (x, y) = ((x / w).clamp(0.0, 1.0), (y / h).clamp(0.0, 1.0));
            let (x, y) = match (w > h, left) {
                (false, _) => (x, y),
                (true, true) => (y, 1.0 - x),
                (true, false) => (1.0 - y, x),
            };
            ((x * 65535.0).round() as u16, (y * 65535.0).round() as u16)
        })
    }

    async fn fingers(&mut self, path: Path) -> Result<()> {
        let place = self.upright().await?;
        if self.touch.is_none() {
            self.touch = Some(self.service::<UniversalHidServiceClient<Stream>>().await?);
            // The first touch would come too short, and a switch doesn't take that.
            sleep(ms(200)).await;
        }
        let touch = self.touch.as_mut().expect("just opened");
        let contact = |n: usize, at: &(u16, u16), touching| TouchscreenContact { identity: 2 + n as u8, touching, x: at.0, y: at.1 };
        let mut down: Vec<(u16, u16)> = Vec::new();
        let mut sent = Ok(());
        for (places, hold) in path.into_iter().chain([(Vec::new(), ms(0))]) {
            // Whatever happens, every finger is lifted again.
            if sent.is_err() && !places.is_empty() {
                continue;
            }
            let now: Vec<_> = places.into_iter().map(&place).collect();
            let mut all: Vec<_> = now.iter().enumerate().map(|(n, at)| contact(n, at, true)).collect();
            all.extend(down.iter().enumerate().skip(now.len()).map(|(n, at)| contact(n, at, false)));
            if !all.is_empty() {
                let done = touch.send_multitouch(&all, None).await;
                sent = sent.and(done);
            }
            down = now;
            sleep(hold).await;
        }
        sent.map_err(|e| {
            self.touch = None;
            format!("touch: {e:?}")
        })
    }

    pub async fn tap(&mut self, at: (f64, f64)) -> Result<()> {
        self.fingers(vec![(vec![at], ms(60))]).await
    }

    pub async fn double_tap(&mut self, at: (f64, f64)) -> Result<()> {
        self.fingers(vec![(vec![at], ms(50)), (vec![], ms(80)), (vec![at], ms(50))]).await
    }

    pub async fn hold(&mut self, at: (f64, f64)) -> Result<()> {
        self.fingers(vec![(vec![at], ms(900))]).await
    }

    pub async fn swipe(&mut self, from: (f64, f64), to: (f64, f64)) -> Result<()> {
        self.fingers(slide(from, to, 320)).await
    }

    /// Picks something up and puts it down elsewhere.
    pub async fn drag(&mut self, from: (f64, f64), to: (f64, f64)) -> Result<()> {
        let mut path = vec![(vec![from], ms(700))];
        path.extend(slide(from, to, 800));
        path.push((vec![to], ms(200)));
        self.fingers(path).await
    }

    /// Two fingers that move apart, or together.
    pub async fn zoom(&mut self, at: Option<(f64, f64)>, larger: bool) -> Result<()> {
        let (w, h) = self.size()?;
        let (x, y) = at.unwrap_or((w / 2.0, h / 2.0));
        let (near, far) = (w * 0.05, w * 0.3);
        let way = if larger { slide((near, 0.0), (far, 0.0), 400) } else { slide((far, 0.0), (near, 0.0), 400) };
        self.fingers(way.into_iter().map(|(r, time)| (vec![(x - r[0].0, y - r[0].0), (x + r[0].0, y + r[0].0)], time)).collect()).await
    }

    /// Presses keys together.
    async fn keys(&mut self, codes: &[u64]) -> Result<()> {
        self.press(0, codes, 12).await
    }

    async fn button(&mut self, code: u64, hold: u64) -> Result<()> {
        self.press(0x0C, &[code], hold).await
    }

    /// `page` 0: the keyboard. `hold`: milliseconds after each step.
    async fn press(&mut self, page: u64, codes: &[u64], hold: u64) -> Result<()> {
        if self.keys.is_none() {
            self.keys = Some(self.service::<IndigoHidClient<Stream>>().await?);
            // It doesn't say when it is ready, and loses what comes before.
            sleep(ms(200)).await;
        }
        let keys = self.keys.as_mut().expect("just opened");
        let mut sent = Ok(());
        let down = codes.iter().map(|c| (*c, ButtonState::Down));
        let up = codes.iter().rev().map(|c| (*c, ButtonState::Up));
        for (code, state) in down.chain(up) {
            // Whatever happens, every key that went down is let go again.
            let done = if page == 0 { keys.send_keyboard(code, state).await } else { keys.send_button(page, code, state).await };
            sent = sent.and(done);
            sleep(ms(hold)).await;
        }
        sent.map_err(|e| {
            self.keys = None;
            format!("keys: {e:?}")
        })
    }

    pub async fn home(&mut self) -> Result<()> {
        self.button(HOME, 40).await
    }

    pub async fn space(&mut self) -> Result<()> {
        self.keys(&[SPACE]).await
    }

    pub async fn app_switcher(&mut self) -> Result<()> {
        self.home().await?;
        sleep(ms(80)).await;
        self.home().await
    }

    pub async fn lock(&mut self) -> Result<()> {
        self.button(LOCK, 200).await
    }

    pub async fn volume(&mut self, louder: bool) -> Result<()> {
        self.button(if louder { LOUDER } else { QUIETER }, 80).await
    }

    /// From the top edge: notifications on the left side, the control centre on the right.
    pub async fn pull_down(&mut self, side: f64) -> Result<()> {
        let (w, h) = self.size()?;
        self.fingers(slide((w * side, 1.0), (w * side, h * 0.7), 300)).await
    }

    /// The back button of the page, or the swipe from the left edge that stands for it.
    pub async fn back(&mut self, screen: &Screen) -> Result<()> {
        if let Some(button) = screen.items[screen.over..].iter().find(|i| i.traits & trait_bit::BACK != 0) {
            return self.tap(button.middle()).await;
        }
        let (w, h) = self.size()?;
        self.fingers(slide((1.0, h * 0.5), (w * 0.8, h * 0.5), 260)).await
    }

    /// Moves the content so that what lies in `direction` comes into view, starting at `from` if given.
    pub async fn scroll(&mut self, direction: &str, from: Option<(f64, f64)>, keyboard: bool) -> Result<()> {
        let (w, h) = self.size()?;
        let (x, y) = from.unwrap_or((w * 0.5, h * if keyboard { 0.3 } else { 0.5 }));
        // Bars at both ends of the screen would take the finger for themselves.
        let (top, bottom) = (h * 0.14, h * if keyboard { 0.5 } else { 0.84 });
        let (tall, wide) = ((bottom - top) * 0.32, w * 0.36);
        let y = y.clamp(top + tall, bottom - tall);
        let (from, to) = match direction {
            "down" => ((x, y + tall), (x, y - tall)),
            "up" => ((x, y - tall), (x, y + tall)),
            "right" => ((w * 0.5 + wide, y), (w * 0.5 - wide, y)),
            "left" => ((w * 0.5 - wide, y), (w * 0.5 + wide, y)),
            _ => return Err("direction: down, up, left, right".into()),
        };
        self.fingers(slide(from, to, 420)).await
    }

    /// Where to touch an item now: it is asked again, since the screen may have moved on while the AI was thinking.
    /// None: it is gone, or shows something else.
    pub async fn aim(&mut self, item: &Item) -> Result<Option<(f64, f64)>> {
        let Some(object) = item.object else { return Ok(Some(item.middle())) };
        let wanted = [attr::FRAME, attr::LABEL, attr::PLACEHOLDER, attr::ACTIVATION_POINT, attr::TRAITS, attr::AUTOMATION_TYPE].map(|a| a as i64);
        let now = self.ax().await?.element_attrs_within(object, &wanted, Duration::from_secs(2)).await.map_err(|e| e.to_string())?;
        let Some((now, frame)) = now.and_then(|e| e.frame.map(|f| (e, f))) else { return Ok(None) };
        // A row of a list is used again for other content. Numbers alone may count on ("12 likes").
        let words = |s: &str| s.chars().filter(|c| c.is_alphabetic()).collect::<String>();
        let label = if now.label.is_empty() { &now.placeholder } else { &now.label };
        if words(label) != words(&item.label) {
            return Ok(None);
        }
        let (dx, dy) = (frame.0 - item.raw.0, frame.1 - item.raw.1);
        let middle = item.middle();
        let mut at = (middle.0 + dx, middle.1 + dy);
        if let Some(p) = now.activation {
            let (x, y) = (p.0 + item.at.0 - item.raw.0, p.1 + item.at.1 - item.raw.1);
            if (item.at.0 + dx..=item.at.0 + dx + item.at.2).contains(&x) && (item.at.1 + dy..=item.at.1 + dy + item.at.3).contains(&y) {
                at = (x, y);
            }
        }
        let (w, h) = self.size()?;
        Ok(((0.0..=w).contains(&at.0) && (0.0..=h).contains(&at.1)).then_some(at))
    }

    /// The screen once it has come to rest, or after 3 seconds as it is.
    pub async fn settled(&mut self, before: Option<&Screen>) -> Result<Screen> {
        let start = Instant::now();
        sleep(ms(300)).await;
        let mut last = self.read().await?;
        loop {
            // An app may need a moment before anything moves at all.
            let waiting = before.is_some_and(|b| b.same(&last)) && start.elapsed() < ms(1300);
            sleep(ms(150)).await;
            let now = self.read().await?;
            let still = now.same(&last);
            last = now;
            if still && !waiting || start.elapsed() > ms(3000) {
                return Ok(last);
            }
        }
    }

    /// The text that was copied last. A large item, such as a photo, would use up the memory iOS gives the extension.
    pub async fn copied(&mut self) -> Result<Option<String>> {
        let mut board: PasteboardServiceClient<Stream> = self.service().await?;
        Ok(link::within("clipboard", 4, board.get_with_policy(GENERAL_PASTEBOARD, DataInclusionPolicy::Threshold(200_000))).await?.text())
    }

    pub async fn copy(&mut self, text: &str) -> Result<()> {
        let mut board: PasteboardServiceClient<Stream> = self.service().await?;
        link::within("clipboard", 4, board.set_text(text, GENERAL_PASTEBOARD)).await
    }

    /// Writes into the field being edited: instead of its text, or after it. Pasted, as keys pass through the phone's
    /// keyboard language.
    pub async fn write(&mut self, field: &Item, text: &str, append: bool) -> Result<()> {
        self.keys(&[COMMAND, if append { DOWN } else { KEY_A }]).await?;
        if text.is_empty() {
            return if append { Ok(()) } else { self.keys(&[DELETE]).await };
        }
        let kept = self.copied().await.ok().flatten();
        self.copy(text).await?;
        let pasted = match self.keys(&[COMMAND, KEY_V]).await {
            Ok(()) => self.pasted(field, text).await,
            Err(e) => Err(e),
        };
        // The owner's own clipboard comes back, whatever happened.
        let _ = self.copy(kept.as_deref().unwrap_or_default()).await;
        pasted
    }

    /// iOS asks the owner about every paste from outside the app. The owner turned this app on to act for them, so it
    /// presses "Allow Paste" for the text it put there itself, and only for that.
    async fn pasted(&mut self, field: &Item, text: &str) -> Result<()> {
        let start = Instant::now();
        let mut asked: Option<Instant> = None;
        let mut answered = false;
        while start.elapsed() < Duration::from_secs(9) {
            sleep(ms(120)).await;
            if let Some(allow) = self.paste_question().await? {
                // The question takes no touch in its first second.
                if asked.get_or_insert_with(Instant::now).elapsed() >= ms(900) {
                    self.tap(allow).await?;
                    (answered, asked) = (true, None);
                    sleep(ms(400)).await;
                }
                continue;
            }
            // An app waiting for the answer can't be read; ask it only once the question is out of the way.
            if !answered && start.elapsed() < ms(2500) {
                continue;
            }
            let now = self.read().await?;
            let shown = now.items.iter().find(|i| i.object == field.object).or_else(|| now.items.iter().find(|i| i.editing()));
            let plain = |s: &str| s.nfc().filter(|c| !c.is_whitespace()).collect::<String>();
            if shown.is_some_and(|i| plain(&i.value).contains(&plain(text)) || plain(&i.label).contains(&plain(text))) {
                return Ok(());
            }
        }
        Err("typed text did not show up in the field".into())
    }

    /// The "Allow Paste" button, while iOS asks about a paste of this service.
    async fn paste_question(&mut self) -> Result<Option<(f64, f64)>> {
        let system = self.system().await?;
        if !system.iter().any(|i| i.label.contains("dtpasteboardd")) {
            return Ok(None);
        }
        let buttons: Vec<_> = system.iter().filter(|i| i.kind == "Button").collect();
        let named = buttons.iter().find(|i| ["Allow Paste", "Cho phép dán", "允许粘贴"].contains(&i.label.as_str()));
        // In other languages by its place: of the two, the first allows.
        Ok(named.or(buttons.first().filter(|_| buttons.len() == 2)).map(|i| i.middle()))
    }

    /// Types a word of the letters a to z. Much faster than `write`, but the phone's keyboard language decides what they become.
    pub async fn spell(&mut self, word: &str) -> Result<()> {
        for letter in word.bytes() {
            self.keys(&[KEY_A + u64::from(letter - b'a')]).await?;
        }
        // A word the cursor has left is no longer corrected into another one.
        self.keys(&[LEFT]).await?;
        self.keys(&[RIGHT]).await
    }

    pub async fn enter(&mut self) -> Result<()> {
        self.keys(&[RETURN]).await
    }
}
