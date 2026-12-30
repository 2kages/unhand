//! What an element is (its XCUIElementType name) and where it is on the screen.
//!
//! Trimmed for Phone Connector: upstream goes on to build `ictl_ui`'s element tree from this; only the type names and
//! [`place`] are kept.
//!
//! Elements of other processes (a keyboard, an extension, a remote view) come with frames relative to the view
//! hosting them, which carries [`trait_bit::REMOTE_HOST`] and comes right before them; they are moved to screen
//! points by that host. Those without a host (home screen widgets) can't be placed and are left out.

use std::collections::{HashMap, HashSet};

use crate::tree::{Element, trait_bit};

/// x, y, width, height in screen points
pub type Frame = (f64, f64, f64, f64);

/// XCUIElementType names, by the enum's value (Apple's public order)
pub const TYPES: [&str; 83] = [
    "Any",
    "Other",
    "Application",
    "Group",
    "Window",
    "Sheet",
    "Drawer",
    "Alert",
    "Dialog",
    "Button",
    "RadioButton",
    "RadioGroup",
    "CheckBox",
    "DisclosureTriangle",
    "PopUpButton",
    "ComboBox",
    "MenuButton",
    "ToolbarButton",
    "Popover",
    "Keyboard",
    "Key",
    "NavigationBar",
    "TabBar",
    "TabGroup",
    "Toolbar",
    "StatusBar",
    "Table",
    "TableRow",
    "TableColumn",
    "Outline",
    "OutlineRow",
    "Browser",
    "CollectionView",
    "Slider",
    "PageIndicator",
    "ProgressIndicator",
    "ActivityIndicator",
    "SegmentedControl",
    "Picker",
    "PickerWheel",
    "Switch",
    "Toggle",
    "Link",
    "Image",
    "Icon",
    "SearchField",
    "ScrollView",
    "ScrollBar",
    "StaticText",
    "TextField",
    "SecureTextField",
    "DatePicker",
    "TextView",
    "Menu",
    "MenuItem",
    "MenuBar",
    "MenuBarItem",
    "Map",
    "WebView",
    "IncrementArrow",
    "DecrementArrow",
    "Timeline",
    "RatingIndicator",
    "ValueIndicator",
    "SplitGroup",
    "Splitter",
    "RelevanceIndicator",
    "ColorWell",
    "HelpTag",
    "Matte",
    "DockItem",
    "Ruler",
    "RulerMarker",
    "Grid",
    "LevelIndicator",
    "Cell",
    "LayoutArea",
    "LayoutItem",
    "Handle",
    "Stepper",
    "Tab",
    "TouchBar",
    "StatusItem",
];

/// The element's type name: the XCUIElementType, or, in a first pushed tree that lacks it, a guess from the traits
pub fn kind(e: &Element) -> &'static str {
    let k = typed_kind(e);
    // the lock screen's passcode field reads as a plain text field here (typed or not); WDA calls it a secure one,
    // which is what finds it when unlocking
    if k == "TextField" && is_passcode_field(e) { "SecureTextField" } else { k }
}

fn typed_kind(e: &Element) -> &'static str {
    if let Some(t) = usize::try_from(e.xc_type).ok().filter(|t| (1..TYPES.len()).contains(t)) {
        return TYPES[t];
    }
    let t = e.traits;
    let has = |bit| t & bit != 0;
    if has(trait_bit::KEYBOARD_KEY) {
        "Key"
    } else if has(trait_bit::SEARCH_FIELD) {
        "SearchField"
    } else if has(trait_bit::TEXT_FIELD) {
        "TextField"
    } else if has(trait_bit::SWITCH) {
        "Switch"
    } else if has(trait_bit::ADJUSTABLE) {
        "Slider"
    } else if has(trait_bit::LINK) {
        "Link"
    } else if has(trait_bit::BUTTON) {
        "Button"
    } else if has(trait_bit::IMAGE) {
        "Image"
    } else if has(trait_bit::STATIC_TEXT) {
        "StaticText"
    } else {
        "Other"
    }
}

/// The lock screen's passcode field. Its value holds two numbers, how many digits were entered and how many there are,
/// in either order: 「共6位数，已输入2位」, "0 of 6 values entered", "0 valeur saisie sur 6", "0 von 6 Werten eingegeben".
/// Known words in the label or the value say so; with none (a language not listed), a 4- or 6-digit total still does
/// when words stand between the numbers: a field showing a time, a fraction or a decimal ("6:00", "2/4", "1.6") is
/// no passcode field, and taking it for one made the screen read as locked
fn is_passcode_field(e: &Element) -> bool {
    let runs = digit_runs(&e.value);
    let [(a, _), (b, sep)] = runs[..] else { return false };
    let total = a.max(b);
    if total == 0 {
        return false;
    }
    let label = e.label.to_lowercase();
    let value = e.value.to_lowercase();
    PASSCODE_LABEL_WORDS.iter().any(|w| label.contains(w))
        || PASSCODE_VALUE_WORDS.iter().any(|w| value.contains(w))
        || (matches!(total, 4 | 6) && sep.chars().any(char::is_alphabetic))
}

/// The numbers in `s`, each with the text before it (since the previous number)
fn digit_runs(s: &str) -> Vec<(u32, &str)> {
    let mut out = Vec::new();
    let (mut after, mut i) = (0, 0);
    let b = s.as_bytes();
    while i < b.len() {
        if b[i].is_ascii_digit() {
            let start = i;
            while i < b.len() && b[i].is_ascii_digit() {
                i += 1;
            }
            out.push((s[start..i].parse().unwrap_or(u32::MAX), &s[after..start]));
            after = i;
        } else {
            i += 1;
        }
    }
    out
}

/// Words in the passcode field's label (lowercase): 「密码栏」, "Passcode field", "Champ de code"
const PASSCODE_LABEL_WORDS: [&str; 3] = ["密码", "passcode", "champ de code"];

/// Words in the passcode field's value (lowercase)
const PASSCODE_VALUE_WORDS: [&str; 7] = ["位", "passcode", "digit", "entered", "saisie", "eingegeben", "introducido"];

/// At least this many one-character elements make a process the keyboard
pub const KEYBOARD_KEYS: usize = 8;

pub fn is_key_char(label: &str) -> bool {
    let mut c = label.chars();
    c.next().is_some() && c.next().is_none()
}

/// Where each element goes, in screen points; None = left out
pub fn place(els: &[Element], keyboard: &HashSet<i64>, web: &HashSet<i64>) -> Vec<Option<Frame>> {
    let app_pid = els.first().map_or(0, Element::pid);
    // Fallback offset per remote pid when remote elements appear as siblings right after their host rather than as
    // descendants of the `REMOTE_HOST` element.
    let mut pid_offset: HashMap<i64, (f64, f64)> = HashMap::new();
    // Subtree-scoped `REMOTE_HOST` frame inherited along `e.parent` so nested remote subtrees and multiple hosts for
    // the same remote process each get their own enclosing host offset.
    let mut subtree_host: Vec<Option<Frame>> = Vec::with_capacity(els.len());
    let mut last_host: Option<Frame> = None;
    let mut out = Vec::with_capacity(els.len());
    for (i, e) in els.iter().enumerate() {
        let parent_host = e.parent.and_then(|p| subtree_host.get(p).copied().flatten());
        let my_host = if e.traits & trait_bit::REMOTE_HOST != 0 && e.frame.is_some() {
            last_host = e.frame;
            e.frame
        } else {
            if e.pid() == app_pid {
                last_host = None;
            }
            parent_host
        };
        subtree_host.push(my_host);

        let parent_out = e.parent.map(|p| out.get(p).copied().flatten().is_some());
        if parent_out == Some(false) {
            // under something left out
            out.push(None);
            continue;
        }
        let Some((x, y, w, h)) = e.frame else {
            out.push(Some((0.0, 0.0, 0.0, 0.0)));
            continue;
        };
        if i == 0 || e.pid() == app_pid {
            out.push(Some((x, y, w, h)));
            continue;
        }
        let chosen_offset = if let Some(hf) = parent_host {
            if w <= hf.2 + 1.0 && h <= hf.3 + 1.0 {
                pid_offset.entry(e.pid()).or_insert((hf.0, hf.1));
                Some((hf.0, hf.1))
            } else {
                pid_offset.get(&e.pid()).copied()
            }
        } else {
            if let Some(hf) = last_host
                && !pid_offset.contains_key(&e.pid())
                && w <= hf.2 + 1.0
                && h <= hf.3 + 1.0
            {
                pid_offset.insert(e.pid(), (hf.0, hf.1));
            }
            pid_offset.get(&e.pid()).copied()
        };
        match chosen_offset {
            Some((dx, dy)) => out.push(Some((x + dx, y + dy, w, h))),
            // the keyboard is kept (it marks the keyboard as shown) even when its keys can't be placed
            None if keyboard.contains(&e.pid()) => out.push(Some((0.0, 0.0, 0.0, 0.0))),
            // a page (WebKit's web content process) is listed without a host, in screen points
            None if web.contains(&e.pid()) => out.push(Some((x, y, w, h))),
            None => out.push(None),
        }
    }
    out
}
