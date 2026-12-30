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
                let line = Line::start(account, route, History(folder.clone()), SignIns::open(folder.with_extension("signins.json")), Network::Wifi, true).unwrap();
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
            _ => println!("raw | read | shot [file] | apps | call <tool> ['{{\"json\":1}}'] | serve <account file> <history folder>"),
        }
        println!("{:?}, at most {:.1} MB held", t.elapsed(), PEAK.load(Relaxed) as f64 / 1e6);
    });
}
