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

/// From the owner's yes until the AI has fetched its token.
const CODE: Duration = Duration::from_secs(60);
/// How long an AI is let in without a question after the owner went to add one.
const EXPECTED: Duration = Duration::from_secs(15 * 60);

/// The AI that waits for the owner's answer. The clock on the wall, as in `relay.rs`: others stand still while the phone sleeps.
struct Asking {
    /// Of the relay's question.
    id: String,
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
    /// The AI that needs no answer, and until when. Without a name: whichever comes first.
    expected: Option<(String, SystemTime)>,
    /// SHA-256 of a code → what it was made for.
    codes: HashMap<String, Code>,
    /// SHA-256 of a token → `{ client, since }`. This is the list the owner sees, and takes from.
    grants: Map<String, Value>,
}

impl SignIns {
    /// `file`: where the list of AIs is kept. Without it nobody has signed in yet.
    pub fn open(file: PathBuf) -> Self {
        let grants = fs::read(&file).ok().and_then(|kept| serde_json::from_slice(&kept).ok()).unwrap_or_default();
        Self { file, asking: None, expected: None, codes: HashMap::new(), grants }
    }

    /// The owner has just taken the address to add this AI, so it is let in without a question. `name`: the relay's name for it, or
    /// nothing for an AI that the relay doesn't know. Then the first one that comes is let in.
    pub fn expect(&mut self, name: &str) {
        self.expected = Some((name.into(), SystemTime::now() + EXPECTED));
    }

    fn is_expected(&self, client: &Value) -> bool {
        self.expected.as_ref().is_some_and(|(name, until)| SystemTime::now() < *until && (name.is_empty() || client["sure"] == true && client["name"] == name.as_str()))
    }

    /// A question of the relay (`auth`), and what goes back at once. To `approve` that is a code if an AI is expected. Else the
    /// owner answers later, with [`Self::answer`]; what goes back then is the no for the AI that asked before, as a newer request
    /// takes the place of an older one.
    pub fn ask(&mut self, message: &Value) -> Option<String> {
        let id = message["id"].as_str()?;
        let text = |key: &str| message[key].as_str().unwrap_or_default().to_string();
        let now = SystemTime::now();
        self.codes.retain(|_, code| code.until > now);
        let reply = match message["auth"].as_str()? {
            "check" => json!({ "id": id, "ok": self.grants.contains_key(&text("grant")) }),
            "approve" => {
                let left = Duration::from_millis(message["left"].as_u64().unwrap_or(0));
                let asking = Asking { id: id.into(), client: message["client"].clone(), redirect: text("redirect"), challenge: text("challenge"), until: now + left };
                if self.is_expected(&asking.client) {
                    return Some(self.let_in(asking));
                }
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

    /// The owner's answer to the AI that asks. What goes back to the relay; nothing if nobody asks.
    pub fn answer(&mut self, yes: bool) -> Option<String> {
        let asking = self.asking.take()?;
        Some(if yes && SystemTime::now() <= asking.until { self.let_in(asking) } else { no(&asking.id) })
    }

    fn let_in(&mut self, asking: Asking) -> String {
        let code = random(40);
        self.codes.insert(sha(&code), Code { client: asking.client, redirect: asking.redirect, challenge: asking.challenge, until: SystemTime::now() + CODE, grant: None });
        json!({ "id": asking.id, "code": code }).to_string()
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
        // The one that was expected is in, and only one was. A try that got no further than its code doesn't count.
        if self.expected.is_some() {
            self.expected = None;
            self.codes.retain(|_, code| code.grant.is_some());
        }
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

    /// For the app's screen: the AI that asks, and those that signed in, the newest first.
    pub fn shown(&mut self) -> Value {
        // The relay has given up on it by then.
        if self.asking.as_ref().is_some_and(|asking| asking.until < SystemTime::now()) {
            self.asking = None;
        }
        let word = |client: &Value, key: &str| client[key].as_str().unwrap_or_default().to_string();
        let asking = self.asking.as_ref().map(|a| json!({ "name": word(&a.client, "name"), "host": word(&a.client, "host"), "sure": a.client["sure"] == true }));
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

#[cfg(test)]
mod tests {
    use super::*;

    const VERIFIER: &str = "a-verifier-of-at-least-forty-three-characters";

    fn file(name: &str) -> PathBuf {
        let file = std::env::temp_dir().join(format!("unhand-signins-{name}-{}.json", std::process::id()));
        let _ = fs::remove_file(&file);
        file
    }

    fn approve(id: &str) -> Value {
        let challenge = URL_SAFE_NO_PAD.encode(digest(&SHA256, VERIFIER.as_bytes()));
        json!({ "id": id, "auth": "approve", "left": 120_000, "redirect": "https://claude.ai/back", "challenge": challenge,
            "client": { "id": "https://claude.ai/client", "name": "Claude", "host": "claude.ai", "sure": true } })
    }

    fn trade(all: &mut SignIns, code: &str, verifier: &str) -> Value {
        let question = json!({ "id": "t", "auth": "token", "code": code, "verifier": verifier, "client": "https://claude.ai/client", "redirect": "https://claude.ai/back" });
        serde_json::from_str(&all.ask(&question).unwrap()).unwrap()
    }

    /// The owner says yes: a code, as the relay's answer to the AI.
    fn let_in(all: &mut SignIns) -> String {
        assert_eq!(all.ask(&approve("a")), None, "the answer waits for the owner");
        let shown = all.shown();
        assert_eq!((shown["asking"]["name"].as_str(), shown["asking"]["host"].as_str(), shown["asking"]["sure"].as_bool()), (Some("Claude"), Some("claude.ai"), Some(true)));
        let answer: Value = serde_json::from_str(&all.answer(true).unwrap()).unwrap();
        assert_eq!(answer["id"], "a");
        assert!(all.shown()["asking"].is_null());
        answer["code"].as_str().unwrap().to_string()
    }

    #[test]
    fn the_owner_lets_an_ai_in_and_takes_it_away() {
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

    /// The owner went to add an AI: it comes in without a question, also at a second try, and only one does.
    #[test]
    fn lets_the_expected_one_in_without_a_question() {
        let mut all = SignIns::open(file("expected"));
        all.expect("Claude");
        let code = |all: &mut SignIns| serde_json::from_str::<Value>(&all.ask(&approve("a")).unwrap()).unwrap()["code"].as_str().unwrap().to_string();
        let lost = code(&mut all);
        let again = code(&mut all);
        assert!(all.shown()["asking"].is_null());
        assert!(trade(&mut all, &again, VERIFIER)["token"].is_string());
        assert_eq!(trade(&mut all, &lost, VERIFIER)["error"], true, "one came in, and no other with it");
        assert_eq!(all.ask(&approve("b")), None, "the next one has to ask");
        assert_eq!(all.shown()["asking"]["name"], "Claude");
        all.answer(false);
        // Another AI, one that only calls itself so, and one that comes too late.
        all.expect("ChatGPT");
        assert_eq!(all.ask(&approve("c")), None);
        all.answer(false);
        all.expect("Claude");
        let mut unsure = approve("d");
        unsure["client"]["sure"] = false.into();
        assert_eq!(all.ask(&unsure), None);
        all.answer(false);
        all.expected = Some(("Claude".into(), SystemTime::now() - Duration::from_secs(1)));
        assert_eq!(all.ask(&approve("e")), None);
        all.answer(false);
        // The owner adds one that the relay has no name for.
        all.expect("");
        unsure["id"] = "f".into();
        assert!(all.ask(&unsure).unwrap().contains("code"));
        let _ = fs::remove_file(&all.file);
    }

    #[test]
    fn nothing_else_lets_anybody_in() {
        let mut all = SignIns::open(file("out"));
        assert_eq!(all.ask(&approve("a")), None);
        assert_eq!(all.answer(false).unwrap(), r#"{"error":true,"id":"a"}"#);
        assert_eq!(all.answer(true), None, "nobody asks any more");
        // A newer request takes the place of the one before.
        assert_eq!(all.ask(&approve("a")), None);
        assert_eq!(all.ask(&approve("b")).unwrap(), r#"{"error":true,"id":"a"}"#);
        assert_eq!(all.answer(false).unwrap(), r#"{"error":true,"id":"b"}"#);
        // Too late for the relay: gone from the screen.
        let mut late = approve("a");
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
