//! AIs that sign in at the relay instead of having the address with the key (`docs/protocol.md`, "Signing in"). All of it is
//! decided and kept here, on the phone: who asks, the codes, and the list of AIs the owner let in. The relay only passes on.

use std::{
    collections::HashMap,
    fs,
    path::PathBuf,
    time::{Duration, SystemTime, UNIX_EPOCH},
};

use base64::{Engine, engine::general_purpose::URL_SAFE_NO_PAD};
use ring::{digest::{SHA256, digest}, rand::{SecureRandom, SystemRandom}};
use serde_json::{Map, Value, json};

/// From the owner's tap until the AI has fetched its token.
const CODE: Duration = Duration::from_secs(60);

/// The AI that waits for the owner's answer. The clock on the wall, as in `relay.rs`: others stand still while the phone sleeps.
struct Asking {
    /// Of the relay's question.
    id: String,
    /// The number on the AI's sign-in page, and the ones the owner chooses from.
    number: String,
    numbers: Vec<String>,
    client: Value,
    redirect: String,
    challenge: String,
    until: SystemTime,
}

struct Code {
    client: Value,
    redirect: String,
    challenge: String,
    until: SystemTime,
    /// What it was traded for.
    grant: Option<String>,
}

pub struct SignIns {
    /// Where the list is kept.
    file: PathBuf,
    asking: Option<Asking>,
    /// SHA-256 of a code → what it was made for.
    codes: HashMap<String, Code>,
    /// SHA-256 of a token → `{ client, since }`. This is the list the owner sees, and takes from.
    grants: Map<String, Value>,
}

impl SignIns {
    /// `file`: where the list of AIs is kept. Without it nobody has signed in yet.
    pub fn open(file: PathBuf) -> Self {
        let grants = fs::read(&file).ok().and_then(|kept| serde_json::from_slice(&kept).ok()).unwrap_or_default();
        Self { file, asking: None, codes: HashMap::new(), grants }
    }

    /// A question of the relay (`auth`), and what goes back at once. To `approve` the owner answers later, with [`Self::tap`];
    /// what goes back then is the no for the AI that asked before, as a newer request takes the place of an older one.
    pub fn ask(&mut self, message: &Value) -> Option<String> {
        let id = message["id"].as_str()?;
        let text = |key: &str| message[key].as_str().unwrap_or_default().to_string();
        let now = SystemTime::now();
        self.codes.retain(|_, code| code.until > now);
        let reply = match message["auth"].as_str()? {
            "check" => json!({ "id": id, "ok": self.grants.contains_key(&text("grant")) }),
            "approve" if text("number").len() == 2 => {
                let (number, left) = (text("number"), Duration::from_millis(message["left"].as_u64().unwrap_or(0)));
                let asking = Asking { id: id.into(), numbers: among(&number), number, client: message["client"].clone(), redirect: text("redirect"), challenge: text("challenge"), until: now + left };
                return self.asking.replace(asking).map(|before| no(&before.id));
            }
            "token" => match self.token(&text("code"), &text("verifier"), &text("client"), &text("redirect")) {
                Some(token) => json!({ "id": id, "token": token }),
                None => return Some(no(id)),
            },
            _ => return Some(no(id)),
        };
        Some(reply.to_string())
    }

    /// The owner's answer to the AI that asks: the number they tapped, or none for a no. Only the number on that AI's page
    /// lets it in: whoever taps it has the page before them, and not a request that somebody else started with the same
    /// address. What goes back to the relay; nothing if nobody asks.
    pub fn tap(&mut self, number: Option<&str>) -> Option<String> {
        let asking = self.asking.take()?;
        let now = SystemTime::now();
        if number != Some(asking.number.as_str()) || now > asking.until {
            return Some(no(&asking.id));
        }
        let code = random(40);
        self.codes.insert(sha(&code), Code { client: asking.client, redirect: asking.redirect, challenge: asking.challenge, until: now + CODE, grant: None });
        Some(json!({ "id": asking.id, "code": code }).to_string())
    }

    /// The AI trades its code for a token. Nothing: the code is not good, and it is spent.
    fn token(&mut self, code: &str, verifier: &str, client: &str, redirect: &str) -> Option<String> {
        let key = sha(code);
        let entry = self.codes.get_mut(&key)?;
        // A code is good once. Whoever comes with it again may have stolen it, so the first one loses the token too.
        if let Some(grant) = &entry.grant {
            if self.grants.remove(grant).is_some() {
                self.save();
            }
            return None;
        }
        let proof = URL_SAFE_NO_PAD.encode(digest(&SHA256, verifier.as_bytes()));
        if entry.client["id"] != client || entry.redirect != redirect || proof != entry.challenge {
            self.codes.remove(&key);
            return None;
        }
        let token = random(40);
        let grant = sha(&token);
        entry.grant = Some(grant.clone());
        let since = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_secs();
        self.grants.insert(grant, json!({ "client": entry.client, "since": since }));
        self.save();
        Some(token)
    }

    /// The name of the AI that has this grant. None: its command must not run.
    pub fn who(&self, grant: &str) -> Option<&str> {
        self.grants.get(grant)?["client"]["name"].as_str()
    }

    /// The owner takes an AI's access away.
    pub fn remove(&mut self, grant: &str) {
        if self.grants.remove(grant).is_some() {
            self.save();
        }
    }

    /// For the app's screen: the AI that asks, with the numbers to choose from, and those that signed in, the newest first.
    pub fn shown(&mut self) -> Value {
        // The relay has given up on it by then.
        if self.asking.as_ref().is_some_and(|asking| asking.until < SystemTime::now()) {
            self.asking = None;
        }
        let word = |client: &Value, key: &str| client[key].as_str().unwrap_or_default().to_string();
        let asking = self.asking.as_ref().map(|a| json!({ "name": word(&a.client, "name"), "host": word(&a.client, "host"), "sure": a.client["sure"] == true, "numbers": a.numbers }));
        let mut grants: Vec<_> = self.grants.iter().map(|(grant, kept)| {
            let client = &kept["client"];
            (kept["since"].as_u64().unwrap_or(0), json!({ "grant": grant, "name": word(client, "name"), "host": word(client, "host"), "sure": client["sure"] == true, "since": kept["since"].as_u64().unwrap_or(0) }))
        }).collect();
        grants.sort_by_key(|(since, _)| std::cmp::Reverse(*since));
        json!({ "asking": asking, "grants": grants.into_iter().map(|(_, grant)| grant).collect::<Vec<_>>() })
    }

    /// Written beside it first, so that the list is whole whenever this stops. If it can't be written, the AIs that came since
    /// have to sign in again after the next start.
    fn save(&self) {
        let new = self.file.with_extension("new");
        if let Err(why) = fs::write(&new, Value::Object(self.grants.clone()).to_string()).and_then(|()| fs::rename(&new, &self.file)) {
            eprintln!("sign-ins: {why}");
        }
    }
}

fn no(id: &str) -> String {
    json!({ "id": id, "error": true }).to_string()
}

fn sha(text: &str) -> String {
    digest(&SHA256, text.as_bytes()).as_ref().iter().map(|b| format!("{b:02x}")).collect()
}

/// A number below `count`, each as likely as the others.
fn below(count: u8) -> u8 {
    let fair = u8::MAX / count * count;
    loop {
        let mut byte = [0];
        SystemRandom::new().fill(&mut byte).expect("the system's random numbers");
        if byte[0] < fair {
            return byte[0] % count;
        }
    }
}

fn random(length: usize) -> String {
    (0..length).map(|_| b"abcdefghijklmnopqrstuvwxyz0123456789"[below(36) as usize] as char).collect()
}

/// The number on the AI's page among two others, in order.
fn among(number: &str) -> Vec<String> {
    let mut all = vec![number.to_string()];
    while all.len() < 3 {
        let other = (10 + below(90)).to_string();
        if !all.contains(&other) {
            all.push(other);
        }
    }
    all.sort();
    all
}

#[cfg(test)]
mod tests {
    use super::*;

    const VERIFIER: &str = "a-verifier-of-at-least-forty-three-characters";

    fn file(name: &str) -> PathBuf {
        let file = std::env::temp_dir().join(format!("unhand-signins-{name}-{}.json", std::process::id()));
        let _ = fs::remove_file(&file);
        file
    }

    fn approve(id: &str, number: &str) -> Value {
        let challenge = URL_SAFE_NO_PAD.encode(digest(&SHA256, VERIFIER.as_bytes()));
        json!({ "id": id, "auth": "approve", "number": number, "left": 120_000, "redirect": "https://claude.ai/back", "challenge": challenge,
            "client": { "id": "https://claude.ai/client", "name": "Claude", "host": "claude.ai", "sure": true } })
    }

    fn trade(all: &mut SignIns, code: &str, verifier: &str) -> Value {
        let question = json!({ "id": "t", "auth": "token", "code": code, "verifier": verifier, "client": "https://claude.ai/client", "redirect": "https://claude.ai/back" });
        serde_json::from_str(&all.ask(&question).unwrap()).unwrap()
    }

    /// The owner taps the number of the page: a code, as the relay's answer to the AI.
    fn let_in(all: &mut SignIns) -> String {
        assert_eq!(all.ask(&approve("a", "76")), None, "the answer waits for the owner");
        let shown = all.shown();
        assert_eq!((shown["asking"]["name"].as_str(), shown["asking"]["host"].as_str(), shown["asking"]["sure"].as_bool()), (Some("Claude"), Some("claude.ai"), Some(true)));
        let numbers: Vec<_> = shown["asking"]["numbers"].as_array().unwrap().iter().map(|n| n.as_str().unwrap()).collect();
        assert!(numbers.len() == 3 && numbers.contains(&"76") && numbers.is_sorted() && numbers[0] != numbers[1] && numbers[1] != numbers[2], "{numbers:?}");
        let answer: Value = serde_json::from_str(&all.tap(Some("76")).unwrap()).unwrap();
        assert_eq!(answer["id"], "a");
        assert!(all.shown()["asking"].is_null());
        answer["code"].as_str().unwrap().to_string()
    }

    #[test]
    fn the_right_number_lets_an_ai_in_and_the_owner_takes_it_away() {
        let file = file("in");
        let mut all = SignIns::open(file.clone());
        let code = let_in(&mut all);
        let token = trade(&mut all, &code, VERIFIER)["token"].as_str().unwrap().to_string();
        assert!(token.len() == 40 && token.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit()));
        let grant = sha(&token);
        assert_eq!(all.who(&grant), Some("Claude"));
        assert_eq!(all.ask(&json!({ "id": "c", "auth": "check", "grant": grant })).unwrap(), r#"{"id":"c","ok":true}"#);
        assert_eq!(all.shown()["grants"][0]["grant"], grant);
        // It is still there after a new start, and the token itself is kept nowhere.
        assert!(!fs::read_to_string(&file).unwrap().contains(&token));
        let mut all = SignIns::open(file.clone());
        assert_eq!(all.who(&grant), Some("Claude"));
        all.remove(&grant);
        assert_eq!(all.who(&grant), None);
        assert_eq!(all.ask(&json!({ "id": "c", "auth": "check", "grant": grant })).unwrap(), r#"{"id":"c","ok":false}"#);
        assert_eq!(SignIns::open(file.clone()).who(&grant), None);
        let _ = fs::remove_file(file);
    }

    #[test]
    fn nothing_else_lets_anybody_in() {
        let mut all = SignIns::open(file("out"));
        for wrong in [Some("77"), None] {
            assert_eq!(all.ask(&approve("a", "76")), None);
            assert_eq!(all.tap(wrong).unwrap(), r#"{"error":true,"id":"a"}"#);
            assert_eq!(all.tap(Some("76")), None, "nobody asks any more");
        }
        // A newer request takes the place of the one before.
        assert_eq!(all.ask(&approve("a", "76")), None);
        assert_eq!(all.ask(&approve("b", "41")).unwrap(), r#"{"error":true,"id":"a"}"#);
        assert_eq!(all.tap(Some("76")).unwrap(), r#"{"error":true,"id":"b"}"#);
        // Too late for the relay: gone from the screen.
        let mut late = approve("a", "76");
        late["left"] = 0.into();
        assert_eq!(all.ask(&late), None);
        std::thread::sleep(Duration::from_millis(5));
        assert!(all.shown()["asking"].is_null());
        // Not the one who asked: the code is spent.
        let code = let_in(&mut all);
        assert_eq!(trade(&mut all, &code, "another-verifier-of-at-least-forty-three-chars")["error"], true);
        assert_eq!(trade(&mut all, &code, VERIFIER)["error"], true);
        // A code that comes a second time may be stolen: the token it gave is taken away.
        let code = let_in(&mut all);
        let token = trade(&mut all, &code, VERIFIER)["token"].as_str().unwrap().to_string();
        assert_eq!(trade(&mut all, &code, VERIFIER)["error"], true);
        assert_eq!(all.who(&sha(&token)), None);
        assert!(all.shown()["grants"].as_array().unwrap().is_empty());
        assert_eq!(all.ask(&json!({ "id": "x", "auth": "something new" })).unwrap(), r#"{"error":true,"id":"x"}"#);
        let _ = fs::remove_file(&all.file);
    }
}
