//! Opens the locked phone with the passcode its owner gave the app. The AI never sees the passcode, nor does the history.
//!
//! How to ask whether the phone is locked is adapted from Freefall, mac/src/phone/lock.rs, Copyright (c) 2026 Senol Dogan, MIT
//! (ios/licenses/Freefall-MIT.txt). The way to the keypad (home button, swipe up), looking at every digit before the next
//! one, a mark on the disk that outlives a crash, and what differs between iPhones (Touch ID, a lock screen on its side,
//! digits left over or lost) follow iphone-control (MIT).

use std::{collections::HashSet, fs, path::PathBuf, sync::{Arc, Mutex}, time::Duration};

use ictl_ax::{Element, node::kind};
use idevice::lockdown::LockdownClient;
use tokio::time::{Instant, sleep};

use crate::{
    link::{self, Result},
    phone::{OWNERS, Phone},
    screen::Screen,
};

const LOCKED: &str = "The iPhone is locked, and its owner has not allowed Unhand to unlock it. Ask the user to unlock it, then try again.";
const STOPPED: &str = "The iPhone is locked. Unhand tried its saved passcode once without success and will not try again. Ask the user to unlock the iPhone and to save the passcode again in the Unhand app.";
const NO_KEYPAD: &str = "The iPhone is locked and did not show its passcode keypad. No digit was entered. It may lie on its side while charging (StandBy), or say that it is unavailable for some minutes. Ask the user to unlock it.";
const OTHER_LENGTH: &str = "The iPhone is locked and asks for a passcode of another length than the saved one. No digit was entered. Ask the user to unlock it and to save the new passcode in the Unhand app.";
const IN_A_CALL: &str = "The iPhone is locked and in a call, so it was left alone. Try again after the call.";
const DIGIT_LOST: &str = "The iPhone is locked. It did not take every digit, so the passcode was not completed; this is no failed try. Try again, or ask the user to unlock it.";
const LEFT_OVER: &str = "The iPhone is locked, and digits that someone typed are left on its keypad. Nothing was added to them. Ask the user to unlock it.";

/// For all steps from a dark screen to the keypad.
const KEYPAD_ARRIVES: Duration = Duration::from_secs(20);
/// A touch or a key doesn't count if its connection is closed sooner (measured by iphone-control, iOS 27.2.1).
const LANDS: Duration = Duration::from_millis(350);
/// How long the lock screen may stay hidden after that connection is closed.
const COMES_BACK: Duration = Duration::from_secs(3);
/// From the home button to a screen that takes a swipe.
const WAKES: Duration = Duration::from_millis(500);
/// The keypad slides in, and iOS looks for a face before.
const STEP: Duration = Duration::from_millis(1500);
/// The lock screen slides away, and takes the touches meant for what is below.
const SLIDES_AWAY: Duration = Duration::from_millis(700);
/// From the last digit to an open phone.
const OPENS: Duration = Duration::from_secs(4);

/// The passcode, and whether it may be used.
pub struct Opener {
    code: Mutex<Option<String>>,
    /// Lies on the disk from the second digit until the phone is open. If it is there before, the last try failed or was cut
    /// off, maybe with a wrong passcode, and iOS locks its owner out after a few of those.
    mark: PathBuf,
}

impl Opener {
    pub fn new(code: Option<String>, mark: PathBuf) -> Self {
        Self { code: Mutex::new(code), mark }
    }

    /// The owner has typed a passcode anew, or taken it away.
    pub fn set(&self, code: Option<String>) {
        *self.code.lock().unwrap() = code;
        let _ = fs::remove_file(&self.mark);
    }

    /// For the app: "off", "ready" or "stopped".
    pub fn state(&self) -> &'static str {
        match (&*self.code.lock().unwrap(), self.mark.exists()) {
            (None, _) => "off",
            (_, true) => "stopped",
            _ => "ready",
        }
    }

    fn code(&self) -> Result<String> {
        match self.state() {
            "off" => Err(LOCKED.into()),
            "stopped" => Err(STOPPED.into()),
            _ => self.code.lock().unwrap().clone().ok_or_else(|| LOCKED.into()),
        }
    }
}

type Point = (f64, f64);

/// The passcode page of the lock screen.
#[derive(Debug, Clone, PartialEq)]
pub struct Keypad {
    /// How many digits it has got.
    pub entered: usize,
    /// How many it takes. None: any number, and then it wants to be told that this was all.
    wanted: Option<usize>,
    /// Where 0 to 9 are.
    pub keys: [Point; 10],
    delete: Option<Point>,
    ok: Option<Point>,
    /// The size of the screen that these places are counted in.
    size: Point,
}

/// The value of a digit in the scripts that iOS counts in: Latin, Arabic, Persian, Hindi, Bengali, Thai and others.
fn digit(c: char) -> Option<usize> {
    let zeros = [0x30, 0x660, 0x6F0, 0x966, 0x9E6, 0xA66, 0xAE6, 0xBE6, 0xC66, 0xCE6, 0xD66, 0xE50, 0x1040, 0x17E0];
    zeros.iter().find_map(|zero| (c as usize).checked_sub(*zero).filter(|d| *d < 10))
}

/// The numbers in "0 of 6 values entered", in whatever order a language has them.
fn numbers(text: &str) -> Vec<usize> {
    let words = text.split(|c| digit(c).is_none()).filter(|n| !n.is_empty());
    words.map(|n| n.chars().filter_map(digit).fold(0usize, |all, d| all.saturating_mul(10).saturating_add(d))).collect()
}

/// How many digits a passcode field holds, and how many it takes. One for any number shows a dot for each.
fn count(value: &str) -> Option<(usize, Option<usize>)> {
    match numbers(value)[..] {
        [a, b] => Some((a.min(b), Some(a.max(b)))),
        [a] => Some((a, None)),
        [] => Some((value.chars().filter(|c| "•●∙⦁".contains(*c)).count(), None)),
        _ => None,
    }
}

/// "2", or "2 ABC".
fn key_label(label: &str) -> Option<usize> {
    let mut all = label.trim().chars();
    let found = digit(all.next()?)?;
    all.next().is_none_or(char::is_whitespace).then_some(found)
}

fn middle(e: &Element) -> Option<Point> {
    e.frame.map(|f| (f.0 + f.2 / 2.0, f.1 + f.3 / 2.0))
}

fn near(a: f64, b: f64) -> bool {
    (a - b).abs() <= 10.0
}

/// The one place where all of them are; None if there is none, or more than one.
fn one(mut places: impl Iterator<Item = Point>) -> Option<Point> {
    let first = places.next()?;
    places.all(|p| near(p.0, first.0) && near(p.1, first.1)).then_some(first)
}

/// Whether the keys lie as on a phone. If not, the places are not what they seem, and a touch would type something else.
fn like_a_phone(k: &[Point; 10]) -> bool {
    let rows = [[1, 2, 3], [4, 5, 6], [7, 8, 9]];
    let row = |r: &[usize; 3]| near(k[r[0]].1, k[r[1]].1) && near(k[r[1]].1, k[r[2]].1) && k[r[0]].0 < k[r[1]].0 && k[r[1]].0 < k[r[2]].0;
    let column = |c: usize| near(k[c].0, k[c + 3].0) && near(k[c].0, k[c + 6].0);
    rows.iter().all(row) && (1..=3).all(column) && k[1].1 < k[4].1 && k[4].1 < k[7].1 && near(k[0].0, k[8].0) && k[8].1 < k[0].1
}

/// Finds it by its ten keys and the one field, not by words: iOS speaks many languages.
fn keypad(all: &[Element]) -> Option<Keypad> {
    let screen = all.first()?.frame?;
    let mut fields = all.iter().filter(|e| ["SecureTextField", "TextField"].contains(&kind(e)));
    let field = fields.next()?;
    if fields.any(|other| other.frame != field.frame || other.value != field.value) {
        return None;
    }
    let (entered, wanted) = count(&field.value)?;
    let find = |keys_only: bool| -> Option<[Point; 10]> {
        let key = |d: usize| one(all.iter().filter(|e| !keys_only || kind(e) == "Key").filter(|e| key_label(&e.label) == Some(d)).filter_map(middle));
        (0..=9).map(key).collect::<Option<Vec<_>>>()?.try_into().ok()
    };
    // A notification that begins with a digit is no key.
    let keys = find(true).or_else(|| find(false))?;
    // iOS tells the places on a phone held upright also when the lock screen has turned with the phone.
    let turn = |p: Point, times: usize| (0..times).fold(p, |(x, y), _| (-y, x));
    let turned = (0..4).find(|times| like_a_phone(&keys.map(|p| turn(p, *times))))?;
    let size = if turned == 0 { (screen.2, screen.3) } else { (screen.2.min(screen.3), screen.2.max(screen.3)) };
    // In the column of the 9 and below it: the lowest button takes a digit back. Without digits it closes the page.
    let nine = turn(keys[9], turned);
    let buttons = || all.iter().filter(|e| kind(e) == "Button").filter_map(|e| middle(e).map(|at| (e, at)));
    let below = buttons().map(|(_, at)| at).filter(|at| near(turn(*at, turned).0, nine.0) && turn(*at, turned).1 > nine.1 + 50.0);
    let delete = below.max_by(|a, b| turn(*a, turned).1.total_cmp(&turn(*b, turned).1));
    let ok = one(buttons().filter(|(e, _)| ["ok", "ок", "好", "确定", "確定", "완료", "확인"].contains(&e.label.trim().to_lowercase().as_str())).map(|(_, at)| at));
    Some(Keypad { entered, wanted, keys, delete, ok, size })
}

/// iPhones with a home button ask for a finger first, on a page with two buttons only: the passcode, and below it Cancel.
fn use_passcode(all: &[Element]) -> Option<Point> {
    let mut buttons: Vec<_> = all.iter().filter(|e| kind(e) == "Button").filter_map(middle).collect();
    let page = !all.iter().any(|e| is_cover_button(e) || kind(e).contains("TextField"));
    buttons.sort_by(|a, b| a.1.total_cmp(&b.1));
    match buttons[..] {
        [upper, lower] if page && (upper.0 - lower.0).abs() <= 20.0 && upper.1 < lower.1 => Some(upper),
        _ => None,
    }
}

/// The buttons at the bottom of the lock screen, and of the page with the notifications.
fn is_cover_button(e: &Element) -> bool {
    e.identifier.ends_with("-orb-button")
}

/// The small padlock at the top, open or closed: in the middle, or at the left of the Dynamic Island. The page with the
/// notifications, which looks the same otherwise, has none.
fn is_padlock(e: &Element, screen: (f64, f64, f64, f64)) -> bool {
    let Some((x, y, w, h)) = e.frame else { return false };
    let small = (4.0..30.0).contains(&w) && (4.0..30.0).contains(&h);
    kind(e) == "Other" && !e.label.trim().is_empty() && small && y < screen.3 * 0.12 && (screen.2 * 0.25..screen.2 * 0.55).contains(&(x + w / 2.0))
}

/// Whether the lock screen, or a dark one, is over everything. `all`: what iOS itself shows in front. `known`: whether the AI
/// has seen this page and goes on with it, as with notifications that it has opened.
fn covers(all: &[Element], known: impl Fn(&Element) -> bool) -> bool {
    let Some(screen) = all.first().and_then(|e| e.frame).filter(|_| all.len() > 1) else { return true };
    let mut buttons = all.iter().filter(|e| is_cover_button(e)).peekable();
    let padlock = all.iter().any(|e| is_padlock(e, screen));
    // Without those buttons, which can be taken away, a small thing at the top of the Home Screen may be something else.
    match buttons.peek() {
        Some(_) => padlock || !buttons.any(known),
        None => padlock && !all.iter().any(|e| kind(e) == "Icon"),
    }
}

/// What unlocking does with a phone. The tests have one that loses digits.
pub(crate) trait Door {
    /// Whether iOS wants the passcode before it lets anyone in.
    async fn locked(&mut self) -> Result<bool>;
    /// Wakes the phone and brings up the keypad. None: not this time. `round`: how often it was tried before.
    async fn knock(&mut self, round: usize) -> Result<Option<Keypad>>;
    async fn press(&mut self, at: Point) -> Result<()>;
    /// Tells a page that takes any number of digits that this was all.
    async fn confirm(&mut self) -> Result<()>;
    /// The passcode page as soon as it is as `wanted`, or else as it is after a while. None: it is gone.
    async fn page(&mut self, wanted: impl Fn(&Keypad) -> bool) -> Option<Keypad>;
}

/// What came of typing the passcode.
#[derive(Debug, PartialEq)]
enum Typed {
    Open,
    /// iOS did not take a digit, and surely has not judged the passcode.
    Lost,
    /// It may have.
    Unknown,
}

/// The keypad, without digits left from before. None: the phone is open now.
async fn empty_keypad(door: &mut impl Door, length: usize) -> Result<Option<Keypad>> {
    let start = Instant::now();
    let mut why = NO_KEYPAD.to_string();
    let mut round = 0;
    while start.elapsed() < KEYPAD_ARRIVES {
        match door.knock(round).await {
            Ok(Some(mut page)) => {
                if page.wanted.is_some_and(|wanted| wanted != length) {
                    return Err(OTHER_LENGTH.into());
                }
                // On a page for any number OK may lie where delete is looked for.
                if page.entered > 0 && page.wanted.is_none() {
                    return Err(LEFT_OVER.into());
                }
                // Home and a new swipe leave them there.
                while page.entered > 0 && let Some(delete) = page.delete {
                    let left = page.entered - 1;
                    if door.press(delete).await.is_err() {
                        break;
                    }
                    match door.page(|page| page.entered == left).await {
                        Some(now) if now.entered == left => page = now,
                        _ => break,
                    }
                }
                if page.entered == 0 {
                    return Ok(Some(page));
                }
                why = LEFT_OVER.into();
            }
            Ok(None) => {}
            Err(e) if e == IN_A_CALL || OWNERS.contains(&e.as_str()) => return Err(e),
            Err(_) => {} // a step that failed: once more from the start
        }
        // Someone may have been faster, by face or by finger.
        if door.locked().await == Ok(false) {
            return Ok(None);
        }
        round += 1;
        sleep(Duration::from_millis(50)).await;
    }
    Err(why)
}

/// Types it once. From the second digit on any touch may complete it, if iOS counts one twice: that is noted before.
async fn type_in(door: &mut impl Door, page: &Keypad, code: &[usize], opener: &Opener) -> Result<Typed> {
    for (n, digit) in code.iter().enumerate() {
        if n == 1 {
            fs::write(&opener.mark, []).map_err(|e| format!("The iPhone is locked, and it can't be noted that a passcode is tried: {e}"))?;
        }
        let last = n + 1 == code.len();
        // Whether the last touch arrived shows below.
        if door.press(page.keys[*digit]).await.is_err() && !last {
            return Ok(Typed::Lost);
        }
        if last && page.wanted.is_some() {
            break; // this one closes the page
        }
        let now = door.page(|page| page.entered == n + 1).await.map(|page| page.entered);
        if now == Some(n + 1) {
            continue;
        }
        if door.locked().await == Ok(false) {
            return Ok(Typed::Open); // a face was faster
        }
        return match now {
            // One digit completes nothing, and a page for any number waits to be told.
            _ if n == 0 => Ok(Typed::Lost),
            _ if page.wanted.is_none() => Err(DIGIT_LOST.into()),
            Some(now) if now == n => Ok(Typed::Lost),
            // Counted twice. It could happen again, and complete a wrong passcode.
            Some(now) if now > n => Err(DIGIT_LOST.into()),
            // Gone, or empty again: iOS may have judged it.
            _ => Ok(Typed::Unknown),
        };
    }
    if page.wanted.is_none() {
        door.confirm().await?;
    }
    let start = Instant::now();
    while start.elapsed() < OPENS {
        sleep(Duration::from_millis(200)).await;
        if door.locked().await == Ok(false) {
            return Ok(Typed::Open);
        }
    }
    Ok(Typed::Unknown)
}

/// Opens a locked phone. True: with the passcode; false: someone else did meanwhile.
async fn unlock(door: &mut impl Door, opener: &Opener) -> Result<bool> {
    let code: Vec<usize> = opener.code()?.chars().filter_map(digit).collect();
    if code.len() < 4 {
        return Err(LOCKED.into());
    }
    // A digit that iOS didn't take is no failed try, but once more is enough.
    for _ in 0..2 {
        let Some(page) = empty_keypad(door, code.len()).await? else { return Ok(false) };
        let typed = type_in(door, &page, &code, opener).await;
        let sure = typed.as_ref().map_or_else(|e| e == DIGIT_LOST, |t| *t != Typed::Unknown);
        if sure {
            let _ = fs::remove_file(&opener.mark);
        }
        match typed? {
            Typed::Open => return Ok(true),
            Typed::Lost => {}
            Typed::Unknown => return Err(STOPPED.into()),
        }
    }
    Err(DIGIT_LOST.into())
}

impl Door for Phone {
    async fn locked(&mut self) -> Result<bool> {
        self.is_locked().await
    }

    async fn knock(&mut self, round: usize) -> Result<Option<Keypad>> {
        self.wake_and_swipe().await?;
        let found = self.lock_screen(STEP, |_| true).await;
        if found.is_some() {
            return Ok(found);
        }
        let Ok((front, _, _)) = self.elements().await else { return Ok(None) };
        if !self.is_springboard(front[0].pid()) {
            return Ok(None);
        }
        if let Some(at) = use_passcode(&front) {
            self.tap(at).await?;
        } else if round > 0 {
            // With a home button the swipe may bring up the notifications instead. A keyboard's space bar brings the keypad.
            self.space().await?;
        } else {
            return Ok(None);
        }
        Ok(self.lock_screen(STEP, |_| true).await)
    }

    async fn press(&mut self, at: Point) -> Result<()> {
        self.tap(at).await
    }

    async fn confirm(&mut self) -> Result<()> {
        match self.lock_screen(STEP, |_| true).await.and_then(|page| page.ok) {
            Some(ok) => self.tap(ok).await,
            None => self.enter().await,
        }
    }

    async fn page(&mut self, wanted: impl Fn(&Keypad) -> bool) -> Option<Keypad> {
        self.lock_screen(STEP, wanted).await
    }
}

impl Phone {
    /// Whether iOS wants the passcode before it lets anyone in.
    pub async fn is_locked(&mut self) -> Result<bool> {
        let mut settings: LockdownClient = self.service().await?;
        let state = link::within("lock state", 4, settings.get_value(Some("PasswordProtected"), None)).await?;
        state.as_boolean().ok_or_else(|| "lock state unknown".into())
    }

    /// If the phone is locked, opens it. True: it was locked and is open now.
    pub async fn let_in(&mut self) -> Result<bool> {
        let mut locked = self.is_locked().await;
        if locked.is_err() {
            locked = self.is_locked().await;
        }
        // If iOS doesn't tell, the command itself says what is wrong.
        let was_locked = locked.unwrap_or(false);
        if was_locked {
            let opener: Arc<Opener> = self.opener.clone().ok_or(LOCKED)?;
            if unlock(self, &opener).await? {
                self.opened = true;
                self.rest();
                sleep(SLIDES_AWAY).await;
            }
            self.last = None; // what was read before is behind the lock screen
        }
        self.uncover().await?;
        Ok(was_locked)
    }

    /// A face, or no passcode at all, unlocks the phone but leaves its lock screen, or a dark one, over everything.
    async fn uncover(&mut self) -> Result<()> {
        for round in 0..3 {
            let front = self.elements().await.map(|(front, _, _)| front);
            // What can't be read here, the command itself will find out about.
            let seen: HashSet<_> = self.last.iter().flat_map(|s| &s.items).filter_map(|i| i.object).collect();
            let known = |e: &Element| e.object.is_some_and(|o| seen.contains(&o));
            if !front.is_ok_and(|front| self.is_springboard(front[0].pid()) && covers(&front, known)) {
                return Ok(());
            }
            // iOS shows one element only for a moment while it changes from one screen to another, or while a key is held.
            if round > 0 {
                self.wake_and_swipe().await?;
                sleep(LANDS).await;
                self.last = None;
            }
            self.rest();
            sleep(SLIDES_AWAY).await;
        }
        // Then the AI is shown what there is.
        Ok(())
    }

    /// The home button wakes the phone, and the swipe asks it to open.
    async fn wake_and_swipe(&mut self) -> Result<()> {
        if self.in_a_call().await {
            return Err(IN_A_CALL.into());
        }
        self.home().await?;
        sleep(WAKES).await;
        let (_, _, w, h) = self.elements().await?.0[0].frame.ok_or("screen size not known")?;
        self.sized((w, h));
        self.swipe((w / 2.0, h - 8.0), (w / 2.0, h * 0.45)).await
    }

    /// Where to touch is counted in the size of the last screen that was read.
    fn sized(&mut self, size: Point) {
        self.last = Some(Screen { size, ..Screen::of(&[], &[], &HashSet::new(), 3.0, false) });
    }

    /// A page that rings, or a call, is in front. A swipe there would do something else.
    async fn in_a_call(&mut self) -> bool {
        let Ok(front) = self.front().await else { return false };
        if self.is_springboard(front) {
            return false;
        }
        let all = self.processes().await.unwrap_or_default();
        all.iter().any(|(pid, file)| *pid == front && file.contains("/InCallService"))
    }

    /// Whether the app that the last command left in front still is. If not, someone uses the phone. Not known: nobody does, as
    /// a phone locked for no reason is better than one that lies open.
    pub async fn left_alone(&mut self) -> bool {
        let Some(left) = self.left else { return true };
        self.front().await.map_or(true, |now| now == left)
    }

    /// Wakes the phone and swipes up until iOS shows its keypad. None: it did not come. Nothing is typed on it.
    pub async fn ask_for_passcode(&mut self) -> Result<Option<Keypad>> {
        for round in 0..3 {
            if let Some(page) = self.knock(round).await? {
                return Ok(Some(page));
            }
        }
        Ok(None)
    }

    /// The passcode page once it is as `wanted`, or as it is `patience` after the lock screen can be read. None: it isn't there.
    ///
    /// As long as a connection for touches or keys is open, iOS hides the lock screen from the screen reader: it gives one
    /// element only. That it has to be closed first was found by iphone-control.
    async fn lock_screen(&mut self, patience: Duration, wanted: impl Fn(&Keypad) -> bool) -> Option<Keypad> {
        sleep(LANDS).await;
        self.rest();
        let start = Instant::now();
        let mut shown: Option<Instant> = None;
        let mut last = None;
        while shown.map_or(start.elapsed() < COMES_BACK, |since| since.elapsed() < patience) {
            if let Ok((front, _, _)) = self.elements().await
                && front.len() > 1
            {
                shown.get_or_insert_with(Instant::now);
                // Only what iOS itself shows counts: an app may draw a page that looks the same.
                last = if self.is_springboard(front[0].pid()) { keypad(&front) } else { None };
                if let Some(page) = &last {
                    self.sized(page.size);
                    if wanted(page) {
                        break;
                    }
                }
            }
            sleep(Duration::from_millis(100)).await;
        }
        last
    }
}

#[cfg(test)]
mod tests {
    use ictl_ax::tree::trait_bit;

    use super::*;

    fn part(label: &str, value: &str, traits: u64, frame: (f64, f64, f64, f64)) -> Element {
        Element { label: label.into(), value: value.into(), traits, frame: Some(frame), ..Default::default() }
    }

    /// The page of an iPhone 15 Plus, as iphone-control recorded it.
    fn page(value: &str) -> Vec<Element> {
        let key = |d: usize| {
            let (row, column) = if d == 0 { (3, 1) } else { ((d - 1) / 3, (d - 1) % 3) };
            part(&d.to_string(), "", trait_bit::KEYBOARD_KEY, (47.0 + column as f64 * 112.0, 317.0 + row as f64 * 108.0, 112.0, 108.0))
        };
        let around = [
            part(" ", "", 0, (0.0, 0.0, 430.0, 932.0)),
            part("Passcode field", value, trait_bit::TEXT_FIELD, (0.0, 220.0, 430.0, 13.0)),
            part("Emergency", "", trait_bit::BUTTON, (47.0, 803.0, 112.0, 108.0)),
            part("Cancel", "", trait_bit::BUTTON, (271.0, 803.0, 112.0, 108.0)),
        ];
        around.into_iter().chain((0..=9).map(key)).collect()
    }

    fn counted(value: &str) -> Option<(usize, Option<usize>)> {
        keypad(&page(value)).map(|k| (k.entered, k.wanted))
    }

    #[test]
    fn knows_the_lock_screens_keypad() {
        let found = keypad(&page("0 of 6 values entered")).expect("a keypad");
        assert_eq!((found.keys[0], found.keys[3], found.delete), ((215.0, 695.0), (327.0, 371.0), Some((327.0, 857.0))));
        // Whatever the language, and its digits.
        for value in ["2 of 6 values entered", "共6位数，已输入2位", "Введено 2 из 6", "Đã nhập 2 trên 6 giá trị", "٢ من ٦"] {
            assert_eq!(counted(value), Some((2, Some(6))), "{value}");
        }
        assert_eq!(counted("0 von 4 Werten eingegeben"), Some((0, Some(4))));
        // Any number of digits.
        assert_eq!((counted(""), counted("•••")), (Some((0, None)), Some((3, None))));
    }

    #[test]
    fn takes_nothing_else_for_a_key() {
        let whole = page("0 of 6 values entered");
        // A key missing, a second field, keys in another order.
        assert_eq!(keypad(&whole[..13]), None);
        assert_eq!(keypad(&[&whole[..], &[part("Search", "", trait_bit::TEXT_FIELD, (0.0, 0.0, 9.0, 9.0))]].concat()), None);
        let mut mixed = whole.clone();
        (mixed[5].label, mixed[6].label) = ("2".into(), "1".into());
        assert_eq!(keypad(&mixed), None);
        // A notification that begins with a digit is none, letters under a digit do no harm.
        let mut more = [&whole[..], &[part("3 Notifications", "", trait_bit::BUTTON, (20.0, 100.0, 300.0, 40.0))]].concat();
        more[6].label = "2 ABC".into();
        assert_eq!(keypad(&more).map(|k| k.keys), keypad(&whole).map(|k| k.keys));
        // Without a way to tell them apart, nothing is typed.
        more.iter_mut().for_each(|e| if e.traits == trait_bit::KEYBOARD_KEY { e.traits = trait_bit::BUTTON });
        assert_eq!(keypad(&more), None);
    }

    /// Places that iphone-control's issue 393 recorded on a phone held sideways.
    #[test]
    fn finds_the_keys_of_a_phone_on_its_side() {
        let places = [(526, 476), (238, 578), (238, 476), (238, 374), (334, 578), (334, 476), (334, 374), (430, 578), (430, 476), (430, 374)];
        let mut all = page("0 of 6 values entered");
        all[0].frame = Some((0.0, 0.0, 951.0, 669.0));
        all.retain(|e| e.traits != trait_bit::BUTTON);
        for (key, (x, y)) in all[2..].iter_mut().zip(places) {
            key.frame = Some((x as f64 - 40.0, y as f64 - 40.0, 80.0, 80.0));
        }
        let found = keypad(&all).expect("a keypad");
        assert_eq!((found.keys[1], found.size), ((238.0, 578.0), (669.0, 951.0)));
    }

    #[test]
    fn knows_what_covers_the_phone() {
        let blank = || part(" ", "", 0, (0.0, 0.0, 428.0, 926.0));
        let named = |id: &str| Element { identifier: id.into(), ..Default::default() };
        // As an iPhone 13 Pro Max (iOS 27.3) tells it, and at the left of the Dynamic Island.
        let padlock = part("Locked", "", 0, (208.0, 58.0, 12.0, 17.0));
        let island = part("Mở khoá", "", 0, (128.0, 21.0, 13.0, 18.0));
        let camera = named("camera-orb-button");
        assert!(covers(&[blank()], |_| true) && covers(&[blank(), padlock.clone(), camera.clone()], |_| true) && covers(&[blank(), island], |_| false));
        // Notifications that the AI has opened; ones that lie there for another reason.
        assert!(!covers(&[blank(), camera.clone()], |_| true) && covers(&[blank(), camera.clone()], |_| false));
        // The Home Screen, also with something in the island.
        let icon = Element { xc_type: 44, ..named("Mail") };
        assert!(!covers(&[blank(), icon.clone()], |_| false) && !covers(&[blank(), icon, padlock], |_| false));
        let button = |y: f64| part("Mật mã", "", trait_bit::BUTTON, (100.0, y, 100.0, 40.0));
        assert_eq!(use_passcode(&[blank(), button(500.0), button(430.0)]), Some((150.0, 450.0)));
        assert_eq!(use_passcode(&[blank(), button(500.0), button(430.0), camera]), None);
        assert_eq!(use_passcode(&page("0 of 6 values entered")), None);
    }

    #[test]
    fn a_failed_try_is_the_last_one() {
        let mark = std::env::temp_dir().join(format!("phonecore-mark-{}", std::process::id()));
        let opener = Opener::new(Some("123456".into()), mark.clone());
        assert_eq!((opener.state(), opener.code()), ("ready", Ok("123456".into())));
        fs::write(&mark, []).unwrap();
        // Also for the next process.
        let opener = Opener::new(Some("123456".into()), mark.clone());
        assert_eq!((opener.state(), opener.code()), ("stopped", Err(STOPPED.into())));
        opener.set(Some("654321".into()));
        assert_eq!(opener.state(), "ready");
        opener.set(None);
        assert_eq!((opener.state(), opener.code()), ("off", Err(LOCKED.into())));
        assert!(!mark.exists());
    }

    /// A phone whose keypad does what `slips` says at the touch with that number: 0 loses it, 2 counts it twice, 9 is a face
    /// that unlocks it.
    struct Fake {
        code: Vec<usize>,
        /// Any number of digits, and OK.
        long: bool,
        typed: Vec<usize>,
        slips: Vec<(usize, usize)>,
        touches: usize,
        /// How often it judged a passcode.
        judged: usize,
        open: bool,
        /// How many knocks bring no keypad.
        deaf: usize,
    }

    impl Fake {
        fn new(code: &[usize]) -> Self {
            Self { code: code.into(), long: false, typed: vec![], slips: vec![], touches: 0, judged: 0, open: false, deaf: 0 }
        }

        fn judge(&mut self) {
            self.judged += 1;
            self.open |= self.typed == self.code;
            self.typed.clear();
        }

        /// Unlocks it with 123456, and tells how that went, how often a passcode was judged, and whether a mark is left.
        async fn meet(&mut self, saved: &str) -> (Result<bool>, usize, bool) {
            static NEXT: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
            let n = NEXT.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
            let opener = Opener::new(Some(saved.into()), std::env::temp_dir().join(format!("phonecore-door-{}-{n}", std::process::id())));
            let done = unlock(self, &opener).await;
            let left = opener.mark.exists();
            let _ = fs::remove_file(&opener.mark);
            (done, self.judged, left)
        }
    }

    impl Door for Fake {
        async fn locked(&mut self) -> Result<bool> {
            Ok(!self.open)
        }

        async fn knock(&mut self, round: usize) -> Result<Option<Keypad>> {
            Ok(if round < self.deaf { None } else { self.page(|_| true).await })
        }

        async fn press(&mut self, at: Point) -> Result<()> {
            let slip = self.slips.iter().find(|(touch, _)| *touch == self.touches).map_or(1, |s| s.1);
            self.touches += 1;
            self.open |= slip == 9;
            if at.0 < 0.0 {
                self.typed.pop();
                return Ok(());
            }
            for _ in 0..slip.min(2) {
                self.typed.push(at.0 as usize);
                if !self.long && self.typed.len() == self.code.len() {
                    self.judge();
                }
            }
            Ok(())
        }

        async fn confirm(&mut self) -> Result<()> {
            self.judge();
            Ok(())
        }

        async fn page(&mut self, _: impl Fn(&Keypad) -> bool) -> Option<Keypad> {
            let keys = std::array::from_fn(|d| (d as f64, 0.0));
            let wanted = (!self.long).then_some(self.code.len());
            (!self.open).then(|| Keypad { entered: self.typed.len(), wanted, keys, delete: Some((-1.0, 0.0)), ok: None, size: (430.0, 932.0) })
        }
    }

    const CODE: [usize; 6] = [1, 2, 3, 4, 5, 6];

    #[tokio::test(start_paused = true)]
    async fn opens_phones_of_all_kinds() {
        assert_eq!(Fake::new(&CODE).meet("123456").await, (Ok(true), 1, false));
        assert_eq!(Fake::new(&CODE[..4]).meet("1234").await, (Ok(true), 1, false));
        assert_eq!(Fake { long: true, ..Fake::new(&[1, 1, 2, 2, 3, 3, 4, 4, 5]) }.meet("112233445").await, (Ok(true), 1, false));
        // The keypad comes late, or with digits that someone left there.
        assert_eq!(Fake { deaf: 2, ..Fake::new(&CODE) }.meet("123456").await, (Ok(true), 1, false));
        assert_eq!(Fake { typed: vec![7, 7, 7], ..Fake::new(&CODE) }.meet("123456").await, (Ok(true), 1, false));
    }

    #[tokio::test(start_paused = true)]
    async fn a_digit_that_goes_astray_costs_no_try() {
        // Whichever is lost: once more from the start. The last one is found out only by the phone staying locked.
        for touch in 0..5 {
            assert_eq!(Fake { slips: vec![(touch, 0)], ..Fake::new(&CODE) }.meet("123456").await, (Ok(true), 1, false), "touch {touch}");
        }
        assert_eq!(Fake { slips: vec![(5, 0)], ..Fake::new(&CODE) }.meet("123456").await, (Err(STOPPED.into()), 0, true));
        // Not for ever.
        assert_eq!(Fake { slips: vec![(1, 0), (4, 0)], ..Fake::new(&CODE) }.meet("123456").await, (Err(DIGIT_LOST.into()), 0, false));
        assert_eq!(Fake { slips: vec![(2, 2)], ..Fake::new(&CODE) }.meet("123456").await, (Err(DIGIT_LOST.into()), 0, false));
        // Counted twice it may complete a wrong one. Then that was the only try.
        assert_eq!(Fake { slips: vec![(4, 2)], ..Fake::new(&CODE) }.meet("123456").await, (Err(STOPPED.into()), 1, true));
        assert_eq!(Fake { long: true, slips: vec![(2, 0)], ..Fake::new(&CODE) }.meet("123456").await, (Err(DIGIT_LOST.into()), 0, false));
    }

    #[tokio::test(start_paused = true)]
    async fn never_tries_what_cannot_be_right() {
        assert_eq!(Fake::new(&CODE).meet("654321").await, (Err(STOPPED.into()), 1, true));
        // Another length: the passcode was changed.
        assert_eq!(Fake::new(&CODE).meet("1234").await, (Err(OTHER_LENGTH.into()), 0, false));
        assert_eq!(Fake { long: true, typed: vec![7], ..Fake::new(&CODE) }.meet("123456").await, (Err(LEFT_OVER.into()), 0, false));
        assert_eq!(Fake { deaf: 9999, ..Fake::new(&CODE) }.meet("123456").await, (Err(NO_KEYPAD.into()), 0, false));
        // A face is faster.
        assert_eq!(Fake { slips: vec![(3, 9)], ..Fake::new(&CODE) }.meet("123456").await, (Ok(true), 0, false));
    }
}
