//! What is on the screen, as short lines an AI can read and act on.
//!
//! Where the keyboard begins (in `Screen::of`) is adapted from iphone-control, crates/ictl-ax/src/node.rs,
//! Copyright (c) 2026 iphone-control contributors, MIT (ios/licenses/iphone-control-MIT.txt).

use std::collections::{HashMap, HashSet};

use ictl_ax::{
    Element, ObjectRef,
    node::{Frame, KEYBOARD_KEYS, is_key_char, kind, place},
    tree::trait_bit,
};

#[derive(Clone, Debug, PartialEq)]
pub struct Item {
    pub object: Option<ObjectRef>,
    pub kind: &'static str,
    pub label: String,
    pub value: String,
    pub traits: u64,
    /// On the screen, in points.
    pub at: Frame,
    /// As the phone gave it: for another process's element, relative to the view that shows it.
    pub raw: Frame,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Screen {
    pub app: String,
    pub pid: i64,
    /// In points.
    pub size: (f64, f64),
    /// The phone's pixels to a point.
    pub dots: f64,
    pub items: Vec<Item>,
    /// How many of the first items belong to a system dialog or banner that lies over the app.
    pub over: usize,
    pub keyboard: bool,
    pub complete: bool,
}

/// The parts of a control that only repeat its text.
const PARTS: [&str; 3] = ["StaticText", "Image", "Other"];
const INPUTS: [&str; 4] = ["TextField", "TextView", "SearchField", "SecureTextField"];

impl Item {
    pub fn is_input(&self) -> bool {
        INPUTS.contains(&self.kind)
    }
    /// A field that typed text goes into right now.
    pub fn editing(&self) -> bool {
        self.is_input() && self.traits & trait_bit::IS_EDITING != 0
    }
    pub fn middle(&self) -> (f64, f64) {
        (self.at.0 + self.at.2 / 2.0, self.at.1 + self.at.3 / 2.0)
    }
}

impl Screen {
    /// `app`: the front app's elements, the app itself first. `over`: what the system shows over it. `web`: the
    /// processes that draw web pages. `dots`: the phone's pixels to a point.
    pub fn of(app: &[Element], over: &[Element], web: &HashSet<i64>, dots: f64, complete: bool) -> Self {
        let root = app.first().cloned().unwrap_or_default();
        let size = root.frame.map_or((0.0, 0.0), |f| (f.2, f.3));
        let mut single: HashMap<i64, usize> = HashMap::new();
        for e in app.iter().filter(|e| !web.contains(&e.pid()) && is_key_char(&e.label) && (e.pid() != root.pid() || kind(e) == "Key")) {
            *single.entry(e.pid()).or_default() += 1;
        }
        let typing: HashSet<i64> = single.into_iter().filter(|(_, n)| *n >= KEYBOARD_KEYS).map(|(pid, _)| pid).collect();
        let foreign: HashSet<i64> = typing.iter().copied().filter(|pid| *pid != root.pid()).collect();
        let keyboard = !typing.is_empty() || app.iter().any(|e| kind(e) == "Keyboard" && e.frame.is_some_and(|f| f.3 > 60.0));

        let shown: Vec<Option<Frame>> = over
            .iter()
            .map(|e| if e.traits & trait_bit::STATUS_BAR != 0 { None } else { e.frame })
            .collect();
        let mut items = listed(over, &shown, size, &HashSet::new());
        let over = items.len();
        items.extend(listed(app, &place(app, &foreign, web), size, &typing));
        Self { app: clean(&root.label), pid: root.pid(), size, dots, items, over, keyboard, complete }
    }

    /// Whether nothing an owner would notice differs.
    pub fn same(&self, other: &Self) -> bool {
        let near = |a: Frame, b: Frame| (a.0 - b.0).abs() < 2.0 && (a.1 - b.1).abs() < 2.0;
        self.pid == other.pid
            && self.items.len() == other.items.len()
            && self.items.iter().zip(&other.items).all(|(a, b)| a.label == b.label && a.value == b.value && near(a.at, b.at))
    }

    /// The lines for the AI, with places in pixels of the screenshot (`scale` pixels to a point).
    pub fn lines(&self, scale: f64) -> String {
        let mut out = String::new();
        for (el, item) in self.items.iter().enumerate() {
            if self.over > 0 && el == 0 {
                out.push_str("-- System dialog or notification, covering the app:\n");
            }
            if self.over > 0 && el == self.over {
                out.push_str("-- Behind it, in the app:\n");
            }
            let (x, y) = item.middle();
            let mut state = Vec::new();
            match (item.kind, item.value.as_str()) {
                (_, "") => {}
                ("Switch" | "Toggle", "1") => state.push("on".to_string()),
                ("Switch" | "Toggle", "0") => state.push("off".to_string()),
                ("Button", "0" | "1") => {}
                (_, value) if value == item.label => {}
                (_, value) => state.push(format!("value \"{}\"", short(value))),
            }
            if item.traits & trait_bit::SELECTED != 0 {
                state.push("selected".into());
            }
            if item.editing() {
                state.push("typing here".into());
            }
            if item.traits & trait_bit::NOT_ENABLED != 0 {
                state.push("not enabled".into());
            }
            let state = if state.is_empty() { String::new() } else { format!(" ({})", state.join(", ")) };
            out.push_str(&format!("[{el}] \"{}\"{}{state} @{:.0},{:.0}\n", short(&item.label), word(item.kind), x * scale, y * scale));
        }
        out
    }
}

fn word(kind: &str) -> &'static str {
    match kind {
        "Button" | "ToolbarButton" | "PopUpButton" | "MenuButton" => " button",
        "TextField" | "TextView" | "SearchField" => " text field",
        "SecureTextField" => " password field",
        "Switch" | "Toggle" => " switch",
        "Link" => " link",
        "Image" => " image",
        "Icon" => " app icon",
        "Cell" => " row",
        "Slider" => " slider",
        "Tab" => " tab",
        "Alert" => " dialog",
        "Key" => " key",
        _ => "",
    }
}

fn clean(s: &str) -> String {
    s.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn short(s: &str) -> String {
    let s = clean(s).replace('"', "'");
    if s.chars().count() <= 300 { s } else { s.chars().take(300).chain("…".chars()).collect() }
}

fn listed(all: &[Element], places: &[Option<Frame>], size: (f64, f64), typing: &HashSet<i64>) -> Vec<Item> {
    let mut items: Vec<Item> = Vec::new();
    // For every element: whether it or something around it was left out, and the listed item it is in.
    let mut hidden = vec![false; all.len()];
    let mut within: Vec<Option<usize>> = vec![None; all.len()];
    for (i, e) in all.iter().enumerate() {
        let parent = e.parent.filter(|p| *p < i);
        hidden[i] = places[i].is_none() || parent.is_some_and(|p| hidden[p]);
        within[i] = parent.and_then(|p| within[p]);
        let Some(at) = places[i].filter(|_| !hidden[i]) else { continue };
        let kind = kind(e);
        let label = clean(if e.label.is_empty() { &e.placeholder } else { &e.label });
        let value = clean(&e.value);
        let input = INPUTS.contains(&kind);
        if parent.is_none() && kind == "Application" || label.is_empty() && value.is_empty() && !input && !matches!(kind, "Button" | "Switch") {
            continue;
        }
        // Letters of the keyboard: `phone_type` is the way to write.
        if typing.contains(&e.pid()) && (is_key_char(&label) || kind == "Key" && !e.identifier.to_lowercase().contains("return")) {
            continue;
        }
        // A container of the whole screen says nothing about what is on it.
        if !input && !matches!(kind, "Button" | "Image" | "StaticText") && at.2 * at.3 > 0.8 * size.0 * size.1 {
            continue;
        }
        let (x, y) = (at.0 + at.2 / 2.0, at.1 + at.3 / 2.0);
        if at.2 < 1.0 || at.3 < 1.0 || !(0.0..=size.0).contains(&x) || !(0.0..=size.1).contains(&y) {
            continue;
        }
        if let Some(outer) = within[i].map(|n| &items[n]) {
            if PARTS.contains(&kind) && (label.is_empty() || outer.label.contains(&label)) {
                continue;
            }
        }
        within[i] = Some(items.len());
        items.push(Item { object: e.object, kind, label, value, traits: e.traits, at, raw: e.frame.unwrap_or_default() });
    }
    items
}
