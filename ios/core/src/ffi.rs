//! The one function the app and its extension call: a request as JSON, an answer as JSON. It may take long.

use std::{ffi::{CStr, CString, c_char}, path::Path, sync::{Arc, Mutex, mpsc}};

use base64::{Engine, engine::general_purpose::STANDARD};
use serde_json::{Value, json};

use crate::{
    ddi,
    history::History,
    link::{Result, Route},
    lock::Opener,
    pair::Offer,
    phone::Phone,
    relay::{Account, Line, Network, thread},
    signin::SignIns,
};

static LINE: Mutex<Option<Arc<Line>>> = Mutex::new(None);
static OFFER: Mutex<Option<Arc<Offer>>> = Mutex::new(None);

/// Answers `{"error": …}` when it fails. Free the answer with [`phonecore_free`].
///
/// # Safety
/// `request` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phonecore(request: *const c_char) -> *mut c_char {
    let request = unsafe { CStr::from_ptr(request) }.to_bytes();
    let answer = std::panic::catch_unwind(|| run(&serde_json::from_slice(request).map_err(|e| e.to_string())?)).unwrap_or(Err("crashed".into()));
    CString::new(answer.unwrap_or_else(|why| json!({ "error": why })).to_string()).unwrap_or_default().into_raw()
}

/// # Safety
/// `answer` came from [`phonecore`] and is not used again.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn phonecore_free(answer: *mut c_char) {
    drop(unsafe { CString::from_raw(answer) });
}

fn run(a: &Value) -> Result<Value> {
    let text = |key: &str| a[key].as_str().map(String::from).ok_or_else(|| format!("{key} missing"));
    let data = |key: &str| STANDARD.decode(text(key)?).map_err(|e| e.to_string());
    let account = || Ok::<_, String>(Account { relay: text("relay")?, id: text("id")?, secret: text("secret")?, key: text("key")?, version: text("version").unwrap_or_else(|_| env!("CARGO_PKG_VERSION").into()) });
    let network = || Ok::<_, String>(match text("network")?.as_str() {
        "wifi" => Network::Wifi,
        "mobile" => Network::Mobile,
        _ => Network::None,
    });
    let line = || LINE.lock().unwrap().clone().ok_or("not started".to_string());
    match text("do")?.as_str() {
        // In the extension: operate the phone for whoever calls at the account's address, if they may (`open`). `history`: a folder.
        // `signins`: the file with the AIs that signed in.
        "start" => {
            let (route, history) = (Route::Loopback { pairing: data("pairing")?, port: 0 }, History(text("history")?.into()));
            let sign_ins = SignIns::open(text("signins")?.into());
            let opener = Opener::new(text("passcode").ok(), history.0.with_file_name("unlocking"));
            *LINE.lock().unwrap() = Some(Line::start(account()?, route, history, sign_ins, network()?, a["open"] == true, opener).map_err(|e| e.to_string())?);
        }
        "stop" => line()?.close(),
        "account" => line()?.change(account()?),
        // The owner typed the passcode anew; without one: took it away.
        "passcode" => line()?.opener.set(text("passcode").ok()),
        "private" => line()?.keep_private(),
        "let_in" => line()?.let_in(a["open"] == true),
        "status" => return Ok(line()?.status()),
        "idle" => return Ok(json!({ "seconds": line()?.idle().as_secs() })),
        "woke" => line()?.moved(None),
        "talk" => line()?.siri(),
        // Which of these apps are on the phone: `ids`, with commas between them.
        "apps" => line()?.find_apps(text("ids")?.split(',').map(String::from).collect()),
        // The owner goes to add an AI, which then signs in without a question. `name`: the relay's name for it, if it has one.
        "expect" => line()?.expect(&text("name").unwrap_or_default()),
        // The owner's answer to an AI that asks to sign in. `allowed`: it let the AI in.
        "answer" => return Ok(json!({ "allowed": line()?.answer(a["yes"] == true) })),
        "remove" => line()?.remove(&text("grant")?),
        "network" => line()?.moved(Some(network()?)),
        // In the app: pair the phone with itself.
        "offer" => {
            let offer = Arc::new(Offer::new(&text("name")?).map_err(|e| e.to_string())?);
            let told = json!({ "service": offer.service(), "port": offer.port().map_err(|e| e.to_string())?, "txt": offer.txt() });
            if let Some(old) = OFFER.lock().unwrap().replace(offer) {
                old.stop.notify_one();
            }
            return Ok(told);
        }
        "accept" => {
            let offer = OFFER.lock().unwrap().clone().ok_or("no offer")?;
            let record = wait(move || async move { offer.accept().await })?;
            return Ok(json!({ "pairing": STANDARD.encode(record) }));
        }
        "withdraw" => {
            if let Some(offer) = OFFER.lock().unwrap().take() {
                offer.stop.notify_one();
            }
        }
        // In the app: bring Apple's developer image onto the phone.
        "image_request" => {
            let (pairing, folder) = (data("pairing")?, text("folder")?);
            let request = wait(move || async move { ddi::request(&mut Phone::new(Route::Loopback { pairing, port: 0 }), Path::new(&folder)).await })?;
            return Ok(json!({ "request": request.map(|r| STANDARD.encode(r)) }));
        }
        "image_install" => {
            let (pairing, folder, answer) = (data("pairing")?, text("folder")?, data("answer")?);
            wait(move || async move { ddi::install(&mut Phone::new(Route::Loopback { pairing, port: 0 }), Path::new(&folder), &answer).await })?;
        }
        other => return Err(format!("unknown: {other}")),
    }
    Ok(json!({}))
}

/// Runs `work` to its end on a thread that has room for the phone's protocols.
fn wait<T: Send + 'static, F: Future<Output = Result<T>>>(work: impl FnOnce() -> F + Send + 'static) -> Result<T> {
    let (tell, hear) = mpsc::channel();
    thread(move || async move { drop(tell.send(work().await)) }).map_err(|e| e.to_string())?;
    hear.recv().unwrap_or(Err("crashed".into()))
}
