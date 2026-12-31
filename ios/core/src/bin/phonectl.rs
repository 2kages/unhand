//! Mac test tool: the same core as the app, with the phone on the cable or the Wi-Fi.
use phonecore::{history::History, link::Route, phone::Phone, relay::{Account, Line, Network}, signin::SignIns};
use std::{alloc::{GlobalAlloc, Layout, System}, sync::atomic::{AtomicUsize, Ordering::Relaxed}, time::Instant};

/// Counts the memory the core holds: iOS ends the tunnel extension above 50 MB.
struct Counting;
static NOW: AtomicUsize = AtomicUsize::new(0);
static PEAK: AtomicUsize = AtomicUsize::new(0);
unsafe impl GlobalAlloc for Counting {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        PEAK.fetch_max(NOW.fetch_add(l.size(), Relaxed) + l.size(), Relaxed);
        unsafe { System.alloc(l) }
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        NOW.fetch_sub(l.size(), Relaxed);
        unsafe { System.dealloc(p, l) }
    }
}
#[global_allocator]
static HEAP: Counting = Counting;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let runtime = tokio::runtime::Builder::new_multi_thread().worker_threads(1).thread_stack_size(8 << 20).enable_all().build().unwrap();
    runtime.block_on(async {
        let mut phone = Phone::new(Route::Usb);
        let t = Instant::now();
        match args.first().map(String::as_str) {
            Some("raw") => {
                let (app, over, whole) = phone.elements().await.unwrap();
                for (name, all) in [("app", app), ("over", over)] {
                    println!("== {name} {}", all.len());
                    for (i, e) in all.iter().enumerate() {
                        println!("{i} p{:?} pid{} {} t{:x} l{:?} v{:?} ph{:?} id{:?} {:?}", e.parent, e.pid(), ictl_ax::node::kind(e), e.traits, e.label, e.value, e.placeholder, e.identifier, e.frame);
                    }
                }
                println!("whole {whole}");
            }
            Some("read") => {
                let s = phone.read().await.unwrap();
                println!("{} {:?} x{} keyboard {} over {} complete {}\n{}", s.app, s.size, s.dots, s.keyboard, s.over, s.complete, s.lines(1.5));
                let t = Instant::now();
                let again = phone.read().await.unwrap();
                println!("again in {:?}, same {}", t.elapsed(), again.same(&s));
            }
            Some("shot") => {
                let (jpeg, w, h) = phone.picture().await.unwrap();
                println!("{w}x{h}, {} KB in {:?}", jpeg.len() / 1024, t.elapsed());
                if let Some(path) = args.get(1) {
                    std::fs::write(path, jpeg).unwrap();
                }
            }
            Some("locked") => println!("locked: {:?}", phone.is_locked().await),
            // Wakes a locked phone up to its passcode page, and types nothing there.
            // One step after the other on a locked phone, to see what each does. Tells how much there is, not what.
            Some("steps") => {
                if args.iter().any(|step| step == "in") {
                    let code = std::io::stdin().lines().next().expect("the passcode on standard input").unwrap().trim().to_string();
                    phone.opener = Some(std::sync::Arc::new(phonecore::lock::Opener::new(Some(code), std::env::temp_dir().join("phonectl-unlocking"))));
                }
                for step in &args[1..] {
                    let t = Instant::now();
                    let said = match step.as_str() {
                        "home" => format!("{:?}", phone.home().await),
                        "lock" => format!("{:?}", phone.lock().await),
                        "up" => format!("{:?}", phone.swipe((214.0, 918.0), (214.0, 400.0)).await),
                        "rest" => { phone.rest(); String::new() }
                        "new" => { phone.unread().await; phone.drop_link(); String::new() }
                        "locked" => format!("{:?}", phone.is_locked().await),
                        // Leaves a digit on the keypad, never as many as a passcode has.
                        "digit" => match phone.ask_for_passcode().await {
                            Ok(Some(page)) if page.entered < 3 => format!("{:?} after {}", phone.tap(page.keys[1]).await, page.entered),
                            other => format!("nothing typed: {}", other.is_ok_and(|page| page.is_some())),
                        },
                        "in" => { let done = phone.let_in().await; format!("{done:?}, by the passcode: {}", phone.opened) }
                        // What of a lock screen there is.
                        "marks" => match phone.elements().await {
                            Ok((front, over, _)) => format!("{} + {} elements, SpringBoard {}, {:?}", front.len(), over.len(), phone.is_springboard(front[0].pid()),
                                front.iter().filter(|e| !e.identifier.is_empty()).map(|e| format!("{} {}", ictl_ax::node::kind(e), e.identifier)).collect::<std::collections::BTreeSet<_>>()),
                            Err(why) => why,
                        },
                        "notes" => { let _ = phone.read().await; format!("{:?}", phone.pull_down(0.2).await) }
                        "light" => match phone.picture().await {
                            Ok((jpeg, w, h)) => format!("{w}x{h}, {} KB", jpeg.len() / 1024),
                            Err(why) => why,
                        },
                        "read" => {
                            // Touches need the size of the screen.
                            let _ = phone.read().await;
                            match phone.elements().await {
                                Ok((front, over, _)) => format!("{} + {} elements, SpringBoard {}, digits {:?}, fields {:?}", front.len(), over.len(), phone.is_springboard(front[0].pid()),
                                    front.iter().filter(|e| e.label.len() == 1 && e.label != " ").map(|e| e.label.as_str()).collect::<String>(),
                                    front.iter().filter(|e| ictl_ax::node::kind(e).contains("TextField")).map(|e| (&e.label, &e.value)).collect::<Vec<_>>()),
                                Err(why) => why,
                            }
                        }
                        ms => { tokio::time::sleep(std::time::Duration::from_millis(ms.parse().unwrap())).await; continue }
                    };
                    println!("{step}: {said} ({:?})", t.elapsed());
                }
                phone.unread().await;
            }
            Some("keypad") => {
                println!("locked: {:?}, keypad: {:?}", phone.is_locked().await, phone.ask_for_passcode().await);
                println!("{:?}", t.elapsed());
                phone.rest();
                if let Ok((front, over, _)) = phone.elements().await {
                    println!("{} and {} elements, SpringBoard in front: {}", front.len(), over.len(), phone.is_springboard(front[0].pid()));
                    for e in front.iter().chain(&over).filter(|e| ictl_ax::node::kind(e).contains("TextField") || e.label.len() == 1) {
                        println!("  {} l{:?} v{:?} {:?}", ictl_ax::node::kind(e), e.label, e.value, e.frame);
                    }
                }
                phone.unread().await;
            }
            // Locks the phone, opens it with the passcode from standard input, and locks it again. Says nothing of the passcode, nor
            // of what is on the screen.
            Some("unlock") => {
                let code = std::io::stdin().lines().next().expect("the passcode on standard input").unwrap().trim().to_string();
                assert!(code.len() >= 4 && code.bytes().all(|b| b.is_ascii_digit()), "a passcode of at least 4 digits; nothing was touched");
                let mark = std::env::temp_dir().join("phonectl-unlocking");
                phone.opener = Some(std::sync::Arc::new(phonecore::lock::Opener::new(Some(code), mark.clone())));
                phone.check().await.expect("a way to the phone");
                println!("connected in {:?}, locked: {:?}", t.elapsed(), phone.is_locked().await);
                if phone.is_locked().await == Ok(false) {
                    phone.lock().await.unwrap();
                    tokio::time::sleep(std::time::Duration::from_secs(4)).await;
                    println!("locked it: {:?}", phone.is_locked().await);
                }
                // Again only as long as no whole passcode was typed.
                for n in 1..=3 {
                    let t = Instant::now();
                    let done = phone.let_in().await;
                    println!("try {n}: {done:?} in {:?}, by the passcode: {}, mark left: {}", t.elapsed(), phone.opened, mark.exists());
                    if done.is_ok() || mark.exists() {
                        break;
                    }
                    if let Ok((front, over, _)) = phone.elements().await {
                        println!("  {} and {} elements, SpringBoard in front: {}", front.len(), over.len(), phone.is_springboard(front[0].pid()));
                        for e in front.iter().chain(&over).filter(|e| ictl_ax::node::kind(e).contains("TextField") || e.label.len() == 1) {
                            println!("  {} l{:?} v{:?} {:?}", ictl_ax::node::kind(e), e.label, e.value, e.frame);
                        }
                    }
                }
                if phone.is_locked().await == Ok(false) {
                    println!("open; the screen has {:?} elements", phone.read().await.map(|s| s.items.len()));
                    // An app to open meanwhile: tells only which of its processes run after a while.
                    if let Some(app) = args.get(1) {
                        println!("opened {app}: {:?}", phone.open(Some(app), None).await.map(|_| ()));
                        tokio::time::sleep(std::time::Duration::from_secs(10)).await;
                        let all = phone.processes().await.unwrap_or_default();
                        println!("running: {:?}", all.iter().filter_map(|(_, file)| file.rsplit('/').next()).filter(|name| name.contains(app.as_str())).collect::<Vec<_>>());
                    }
                    phone.lock().await.unwrap();
                    tokio::time::sleep(std::time::Duration::from_secs(2)).await;
                    println!("locked again: {:?}", phone.is_locked().await);
                }
                phone.unread().await;
            }
            Some("apps") => {
                phone.load_apps().await.unwrap();
                println!("{} apps in {:?}: {}", phone.app_names().len(), t.elapsed(), phone.app_names().join(", "));
            }
            Some("call") => {
                let input = args.get(2).map_or(serde_json::json!({}), |a| serde_json::from_str(a).expect("arguments as JSON"));
                let reply = phonecore::tools::call(&mut phone, args.get(1).expect("tool"), &input).await;
                println!("{}{}", reply.text, reply.image.map_or(String::new(), |i| format!("picture {} KB\n", i.len() / 1024)));
            }
            Some("serve") => {
                // relay, id, secret, key: kept in a file, as they open the phone to whoever has them
                let file = std::fs::read_to_string(args.get(1).expect("account file")).unwrap();
                let mut parts = file.split_whitespace().map(String::from);
                let mut next = || parts.next().expect("relay id secret key");
                let account = Account { relay: next(), id: next(), secret: next(), key: next(), version: env!("CARGO_PKG_VERSION").into() };
                let folder = std::path::PathBuf::from(args.get(2).expect("history folder"));
                // NO_PHONE: the line to the relay alone, without looking for a phone.
                let route = if std::env::var_os("NO_PHONE").is_some() { Route::Loopback { pairing: Vec::new(), port: 0 } } else { Route::Usb };
                let line = Line::start(account, route, History(folder.clone()), SignIns::open(folder.with_extension("signins.json")), Network::Wifi, true, phonecore::lock::Opener::new(None, std::env::temp_dir().join("unlocking"))).unwrap();
                // "closed" and "open" do what the app's switch for MCP does, Enter what the other one does. "tap 76" and "tap"
                // answer an AI that asks to sign in, "remove <grant>" takes one's access away.
                let own = line.clone();
                std::thread::spawn(move || {
                    for said in std::io::stdin().lines().map_while(Result::ok) {
                        if ["open", "closed"].contains(&said.as_str()) {
                            own.let_in(said == "open");
                        } else if let Some(number) = said.strip_prefix("tap") {
                            own.tap(Some(number.trim()).filter(|n| !n.is_empty()));
                        } else if let Some(grant) = said.strip_prefix("remove ") {
                            own.remove(grant.trim());
                        } else {
                            own.close();
                            std::process::exit(0);
                        }
                    }
                });
                let mut before = String::new();
                loop {
                    let now = line.status().to_string();
                    if now != before {
                        println!("{:?} {now}", t.elapsed());
                        before = now;
                    }
                    tokio::time::sleep(std::time::Duration::from_millis(200)).await;
                }
            }
            _ => println!("raw | read | locked | keypad | unlock | shot [file] | apps | call <tool> ['{{\"json\":1}}'] | serve <account file> <history folder>"),
        }
        println!("{:?}, at most {:.1} MB held", t.elapsed(), PEAK.load(Relaxed) as f64 / 1e6);
    });
}
