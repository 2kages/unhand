//! What every conversation did on the phone, for its owner to look up later. It is kept on the phone and nowhere else.
//!
//! One folder per conversation, `<start>-<hash>`, with a line for every call in `calls.jsonl` and the pictures they name.

use std::{
    fs::{self, File},
    io::{Result, Write},
    path::{Path, PathBuf},
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use serde_json::{Value, json};

const CALLS: &str = "calls.jsonl";
/// Calls that don't name their conversation belong to a new one after such a pause.
const PAUSE: Duration = Duration::from_secs(30 * 60);
/// The room for pictures. Beyond it the oldest go; what was done stays.
const ROOM: u64 = 500 << 20;

pub struct History(pub PathBuf);

impl History {
    /// `from`: who called (`caller` in `relay/src/index.js`). `call`: what to write down.
    pub fn add(&self, from: &Value, at: SystemTime, mut call: Value, picture: Option<&[u8]>) -> Result<()> {
        let folder = self.conversation(from, at)?;
        let since = at.duration_since(UNIX_EPOCH).unwrap_or_default();
        if let Some(picture) = picture {
            let name = format!("{}.jpg", since.as_millis());
            fs::write(folder.join(&name), picture)?;
            call["picture"] = name.into();
        }
        call["at"] = since.as_secs_f64().into();
        call["client"] = from["client"].clone();
        File::options().create(true).append(true).open(folder.join(CALLS))?.write_all(format!("{call}\n").as_bytes())
    }

    fn conversation(&self, from: &Value, at: SystemTime) -> Result<PathBuf> {
        let hash = ring::digest::digest(&ring::digest::SHA256, from["session"].as_str().unwrap_or_default().as_bytes());
        let hash: String = hash.as_ref()[..6].iter().map(|b| format!("{b:02x}")).collect();
        let last = listed(&self.0).into_iter().rfind(|f| f.to_string_lossy().ends_with(&hash));
        let used = |f: &PathBuf| fs::metadata(f.join(CALLS)).and_then(|m| m.modified()).is_ok_and(|t| at.duration_since(t).unwrap_or_default() < PAUSE);
        if let Some(folder) = last.filter(|f| from["lasting"] == true || used(f)) {
            return Ok(folder);
        }
        self.make_room(ROOM)?;
        let folder = self.0.join(format!("{}-{hash}", at.duration_since(UNIX_EPOCH).unwrap_or_default().as_secs()));
        fs::create_dir_all(&folder)?;
        Ok(folder)
    }

    fn make_room(&self, mut room: u64) -> Result<()> {
        for picture in listed(&self.0).iter().rev().flat_map(|f| listed(f).into_iter().rev()).filter(|p| p.extension().is_some_and(|e| e == "jpg")) {
            room = room.saturating_sub(fs::metadata(&picture)?.len());
            if room == 0 {
                fs::remove_file(picture)?;
            }
        }
        Ok(())
    }
}

/// What is in a folder, the oldest first: every name begins with a time.
fn listed(folder: &Path) -> Vec<PathBuf> {
    let mut all: Vec<_> = fs::read_dir(folder).into_iter().flatten().filter_map(|e| Some(e.ok()?.path())).collect();
    all.sort_unstable();
    all
}

/// A call for the history, without the picture.
pub fn call(tool: &str, args: &Value, did: &str, took: Duration, error: bool, text: &str) -> Value {
    json!({ "tool": tool, "args": args, "did": did, "ms": took.as_millis() as u64, "error": error, "text": text })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn keeps_every_conversation_apart() {
        let place = std::env::temp_dir().join(format!("phonecore-history-{}", std::process::id()));
        let history = History(place.clone());
        let start = SystemTime::now();
        let add = |session: &str, lasting: bool, minutes: u64, picture: Option<&[u8]>| {
            let from = json!({ "client": "ChatGPT", "session": session, "lasting": lasting });
            let made = call("phone_read", &json!({ "why": "look" }), "Read the screen", Duration::from_millis(12), false, "a\nb");
            history.add(&from, start + Duration::from_secs(minutes * 60), made, picture).unwrap();
        };
        add("one", true, 0, Some(&[1; 100]));
        add("two", false, 1, Some(&[2; 100]));
        add("one", true, 2, None);
        add("two", false, 3, None);
        assert_eq!(listed(&place).len(), 2);
        // An hour later it is the same conversation only for a client that names it.
        add("one", true, 100, None);
        assert_eq!(listed(&place).len(), 2);
        add("two", false, 100, None);
        let all = listed(&place);
        assert_eq!(all.len(), 3);

        let lines: Vec<Value> = fs::read_to_string(all[0].join(CALLS)).unwrap().lines().map(|l| serde_json::from_str(l).unwrap()).collect();
        assert_eq!(lines.len(), 3);
        assert_eq!((&lines[0]["client"], &lines[0]["text"], &lines[0]["args"]["why"]), (&json!("ChatGPT"), &json!("a\nb"), &json!("look")));
        assert!(all[0].join(lines[0]["picture"].as_str().unwrap()).exists());

        // Too little room: the older picture goes, all lines stay.
        history.make_room(150).unwrap();
        assert_eq!((listed(&all[0]).len(), listed(&all[1]).len()), (1, 2));
        fs::remove_dir_all(place).unwrap();
    }
}
