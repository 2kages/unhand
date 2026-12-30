//! What idevice's clients of the phone's services send for every call that our core makes, and what they read in the answers, for
//! the tests of the Swift code that does the same:
//! cargo run --example vectors_phoneservices > ../PhoneCore/Tests/PhoneServicesTests/Vectors/services.json

use idevice::{
    IdeviceError, ReadWrite, RsdService,
    core_device::{
        AppServiceClient, ButtonState, CoreDeviceServiceClient, DataInclusionPolicy, GENERAL_PASTEBOARD, ImageFormat, IndigoHidClient, PasteboardServiceClient,
        ScreenCaptureServiceClient, TouchscreenContact, UniversalHidServiceClient, build_multitouch_report,
    },
    installation_proxy::InstallationProxyClient,
    springboardservices::SpringBoardServicesClient,
    xpc,
    xpc::{Dictionary, XPCObject},
};
use plist::Value as Plist;
use serde_json::{Value, json};
use uuid::Uuid;

#[path = "vectors_phonexpc.rs"]
#[allow(dead_code)]
mod wire;
use wire::{answer, exchange, frame, greeting, hex, opened, pattern, plain};

type Stream = Box<dyn ReadWrite>;

fn text(e: IdeviceError) -> String {
    e.to_string()
}

fn output(object: XPCObject) -> XPCObject {
    xpc!({ "CoreDevice.output": object })
}

fn said(object: XPCObject) -> Vec<u8> {
    [greeting(), answer(3, object, 16384)].concat()
}

/// As the older services say it.
fn plists(all: &[Plist]) -> Vec<u8> {
    let mut out = Vec::new();
    for message in all {
        let mut body = Vec::new();
        message.to_writer_binary(&mut body).unwrap();
        out.extend((body.len() as u32).to_be_bytes());
        out.extend(body);
    }
    out
}

fn dictionary<const N: usize>(all: [(&str, Plist); N]) -> Plist {
    Plist::Dictionary(all.into_iter().map(|(k, v)| (k.to_string(), v)).collect())
}

async fn processes() -> Vec<Value> {
    let cases = [
        ("some", output(xpc!({ "processTokens": [
            { "processIdentifier": 1i64, "executableURL": { "relative": "file:///sbin/launchd" } },
            { "processIdentifier": 0i64 },
            { "processIdentifier": 4_000_000_000u64, "executableURL": { "relative": "file:///System/Library/CoreServices/SpringBoard.app/SpringBoard" }, "more": true },
        ] }))),
        ("none", output(xpc!({ "processTokens": XPCObject::Array(vec![]) }))),
        ("a number too large", output(xpc!({ "processTokens": [{ "processIdentifier": 5_000_000_000u64 }] }))),
        ("a token without a number", output(xpc!({ "processTokens": [{ "processIdentifier": 1i64 }, { "executableURL": { "relative": "x" } }] }))),
        ("a file without a path", output(xpc!({ "processTokens": [{ "processIdentifier": 1i64, "executableURL": { "base": "x" } }] }))),
        ("no list", output(xpc!({ "other": 1i64 }))),
        ("no answer", xpc!({ "other": 1i64 })),
        ("not a dictionary", xpc!(["x"])),
    ];
    let mut all = Vec::new();
    for (name, object) in cases {
        let done = exchange(name, said(object), async |s| {
            let found = AppServiceClient::new(s).await.map_err(text)?.list_processes().await.map_err(text)?;
            Ok(found.into_iter().map(|p| json!({ "pid": p.pid, "file": p.executable_url.map(|u| u.relative) })).collect())
        });
        all.push(done.await);
    }
    all
}

async fn signals() -> Vec<Value> {
    let time = XPCObject::Date(std::time::UNIX_EPOCH + std::time::Duration::from_secs(1_798_675_200));
    let process = || xpc!({ "processIdentifier": 345i64 });
    let cases = [
        ("done", output(xpc!({ "process": process(), "deviceTimestamp": time.clone(), "signal": 9i64 }))),
        ("no process", output(xpc!({ "deviceTimestamp": time.clone(), "signal": 9i64 }))),
        ("no time", output(xpc!({ "process": process(), "signal": 9i64 }))),
        ("no signal", output(xpc!({ "process": process(), "deviceTimestamp": time }))),
    ];
    let mut all = Vec::new();
    for (name, object) in cases {
        let done = exchange(name, said(object), async |s| {
            let done = AppServiceClient::new(s).await.map_err(text)?.send_signal(345, 9).await.map_err(text)?;
            Ok(json!({ "pid": done.process.pid, "signal": done.signal }))
        });
        all.push(done.await);
    }
    all
}

/// The two calls that `apps.rs` and `phone.rs` make without a client of their own.
async fn calls() -> Vec<Value> {
    let launch = |url: Option<&str>| {
        let nothing = || XPCObject::Dictionary(Dictionary::new());
        xpc!({
            "applicationSpecifier": { "bundleIdentifier": { "_0": "com.apple.mobilesafari" } },
            "options": {
                "arguments": Vec::<&str>::new(),
                "environmentVariables": nothing(),
                "standardIOUsesPseudoterminals": true,
                "startStopped": false,
                "terminateExisting": false,
                "user": { "active": true },
                "platformSpecificOptions": &b"<plist version=\"1.0\"><dict/></plist>"[..],
                "payloadURL":? url.map(|url| xpc!({ "relative": url })),
                "installationResult": {
                    "applicationBundleId": "com.apple.mobilesafari",
                    "installationURL": { "relative": "file:///" },
                    "databaseUUID": Uuid::nil(),
                    "databaseSequenceNumber": 0u64,
                    "_persistentIdentifier": Vec::<u8>::new(),
                },
            },
            "standardIOIdentifiers": nothing(),
        })
        .to_dictionary()
    };
    let launched = output(xpc!({ "processToken": { "processIdentifier": 777i64 } }));
    let display = output(xpc!({ "displays": [{ "external": false, "nativeSize": [1206.0, 2622.0] }] }));
    let refused = xpc!({ "CoreDevice.error": { "code": 5i64 } });
    let mut all = Vec::new();
    for (name, feature, input, object) in [
        ("launch", "com.apple.coredevice.feature.launchapplication", launch(None), launched.clone()),
        ("launch with a link", "com.apple.coredevice.feature.launchapplication", launch(Some("https://example.com/?q=ảnh")), launched),
        ("display", "com.apple.coredevice.feature.getdisplayinfo", None, display),
        ("refused", "com.apple.coredevice.feature.getdisplayinfo", None, refused),
    ] {
        let done = exchange(name, said(object), async |s| {
            let mut client = CoreDeviceServiceClient::new(s).await.map_err(text)?;
            Ok(plain(&client.invoke(feature, input).await.map_err(text)?))
        });
        all.push(done.await);
    }
    all
}

async fn screenshots() -> Vec<Value> {
    let mut all = Vec::new();
    for (name, format, object) in [
        ("png", ImageFormat::Png, output(xpc!({ "image": pattern(40_000) }))),
        ("jpeg", ImageFormat::Jpeg, output(xpc!({ "image": pattern(10) }))),
        ("no image", ImageFormat::Png, output(xpc!({ "image": "none" }))),
    ] {
        let done = exchange(name, said(object), async |s| {
            let mut client = ScreenCaptureServiceClient::from_stream(Box::new(s) as Stream).await.map_err(text)?;
            Ok(json!(hex(&client.take_screenshot(None, format).await.map_err(text)?)))
        });
        all.push(done.await);
    }
    all
}

const TIME: u64 = 0x0011_2233_4455_6677;

fn touches() -> Vec<Vec<TouchscreenContact>> {
    let at = |identity, touching, x, y| TouchscreenContact { identity, touching, x, y };
    vec![
        vec![at(2, true, 0, 0)],
        vec![at(2, true, 32768, 12345)],
        vec![at(2, false, 65535, 65535)],
        vec![at(2, true, 0x1234, 0x5678), at(3, true, 0x9abc, 0xdef0)],
        vec![at(2, true, 1, 2), at(3, false, 3, 4)],
        vec![],
        (0..5).map(|n| at(n, n % 2 == 0, 100 * u16::from(n), 200)).collect(),
    ]
}

fn reports() -> Vec<Value> {
    let written = |all: &[TouchscreenContact]| -> Value { all.iter().map(|c| json!([c.identity, c.touching, c.x, c.y])).collect() };
    let one = |identity| TouchscreenContact { identity, touching: true, x: 0, y: 0 };
    let mut cases = touches();
    cases.extend([vec![one(1); 6], vec![one(1); 2], vec![one(5)]]);
    let made = cases.iter().map(|contacts| match build_multitouch_report(contacts, Some(TIME)) {
        Ok(report) => json!({ "contacts": written(contacts), "report": hex(&report) }),
        Err(e) => json!({ "contacts": written(contacts), "error": e.to_string() }),
    });
    made.collect()
}

async fn hands() -> Vec<Value> {
    let touching = |count: usize| {
        async move |s| {
            let mut touch = UniversalHidServiceClient::new(opened(s).await?);
            for contacts in touches().iter().cycle().take(count) {
                touch.send_multitouch(contacts, Some(TIME)).await.map_err(text)?;
            }
            Ok(Value::Null)
        }
    };
    // So many that the window is used up: the phone gives more room twice.
    let room = |more: u32| [frame(8, 0, 0, &more.to_be_bytes()), frame(8, 0, 1, &more.to_be_bytes())].concat();
    let mut all = vec![
        exchange("touches", vec![], touching(touches().len())).await,
        exchange("many touches", [room(65_000), room(65_000)].concat(), touching(400)).await,
    ];
    let keys = exchange("keys", vec![], async |s| {
        let mut keys = IndigoHidClient::new(opened(s).await?);
        for code in [0xE3u64, 0x04, 0x19, 0x28, 0x2A, 0x4F, 0x50, 0x51] {
            keys.send_keyboard(code, ButtonState::Down).await.map_err(text)?;
            keys.send_keyboard(code, ButtonState::Up).await.map_err(text)?;
        }
        for code in [0x40u64, 0x30, 0xE9, 0xEA] {
            keys.send_button(0x0C, code, ButtonState::Down).await.map_err(text)?;
            keys.send_button(0x0C, code, ButtonState::Up).await.map_err(text)?;
        }
        Ok(Value::Null)
    });
    all.push(keys.await);
    all
}

async fn clipboard() -> Vec<Value> {
    let item = |data: XPCObject| xpc!({ "types": ["public.utf8-plain-text"], "data": data });
    let snapshot = |items: XPCObject| xpc!({ "command": "PULL_REPLY", "pasteboard": { "metadata": { "pasteboardName": "general", "changeCount": 4i64 }, "items": items } });
    let bytes = |s: &str| xpc!({ "data": s.as_bytes() });
    let cases = [
        ("text", snapshot(xpc!([item(xpc!({ "public.text": bytes("later"), "public.utf8-plain-text": bytes("Xin chào 👋") }))]))),
        ("bare", xpc!({ "items": [item(xpc!({ "public.plain-text": bytes("bare") }))] })),
        ("not UTF-8", snapshot(xpc!([item(xpc!({ "public.utf8-plain-text": { "data": vec![0xffu8, 0xfe] }, "public.text": bytes("other") }))]))),
        ("second item", snapshot(xpc!([item(xpc!({ "public.png": { "size": 900_000i64 } })), item(xpc!({ "public.text": bytes("two") }))]))),
        ("too large", snapshot(xpc!([item(xpc!({ "public.utf8-plain-text": { "size": 900_000i64 } }))]))),
        ("an error", snapshot(xpc!([item(xpc!({ "public.utf8-plain-text": { "error": { "code": 1i64 } } }))]))),
        ("empty", snapshot(XPCObject::Array(vec![]))),
        ("not a dictionary", xpc!(["x"])),
    ];
    let mut all = Vec::new();
    for (name, object) in cases {
        let done = exchange(name, said(object), async |s| {
            let mut board = PasteboardServiceClient::from_stream(Box::new(s) as Stream).await.map_err(text)?;
            Ok(json!(board.get_with_policy(GENERAL_PASTEBOARD, DataInclusionPolicy::Threshold(200_000)).await.map_err(text)?.text()))
        });
        all.push(done.await);
    }
    for (name, words) in [("copy", "Xin chào 👋"), ("copy nothing", "")] {
        let done = exchange(name, said(xpc!({ "command": "SET_REPLY" })), async |s| {
            let mut board = PasteboardServiceClient::from_stream(Box::new(s) as Stream).await.map_err(text)?;
            board.set_text(words, GENERAL_PASTEBOARD).await.map_err(text)?;
            Ok(json!(words))
        });
        all.push(done.await);
    }
    all
}

/// The older services. What they write is XML, which each language lays out in its own way: compare what it says.
async fn older() -> Vec<Value> {
    let checked = || vec![dictionary([("Request", "RSDCheckin".into())]), dictionary([("Request", "StartService".into())])];
    let app = |id: &str| dictionary([("CFBundleIdentifier", id.into()), ("Path", format!("/Applications/{id}.app").into())]);
    let list = |apps: Vec<Plist>, status: &str| dictionary([("CurrentList", Plist::Array(apps)), ("Status", status.into())]);
    let with = |more: Vec<Plist>| plists(&[checked(), more].concat());
    let mut all = Vec::new();
    for (name, inbound) in [
        ("apps", with(vec![list(vec![app("a"), app("b")], "BrowsingApplications"), list(vec![app("c")], "BrowsingApplications"), dictionary([("Status", "Complete".into())])])),
        ("apps with the end in the last part", with(vec![list(vec![app("a")], "BrowsingApplications"), list(vec![app("b")], "Complete")])),
        ("apps refused", with(vec![dictionary([("Error", "APIInternalError".into()), ("ErrorDescription", "no".into())])])),
        ("apps of a phone that ends it", with(vec![])),
        ("apps without check-in", plists(&[dictionary([("Request", "RSDCheckin".into())]), dictionary([("Request", "Other".into())])])),
    ] {
        let done = exchange(name, inbound, async |s| {
            let mut options = plist::Dictionary::new();
            options.insert("ApplicationType".into(), "Any".into());
            options.insert("ReturnAttributes".into(), Plist::Array(vec!["CFBundleIdentifier".into(), "Path".into()]));
            let mut client = InstallationProxyClient::from_stream(Box::new(s) as Stream).await.map_err(text)?;
            let apps = client.browse(Some(Plist::Dictionary(options))).await.map_err(text)?;
            Ok(apps.iter().map(|a| json!(a.as_dictionary().unwrap()["CFBundleIdentifier"].as_string())).collect())
        });
        all.push(done.await);
    }
    for (name, message) in [
        ("orientation 0", dictionary([("interfaceOrientation", 0.into())])),
        ("orientation 1", dictionary([("interfaceOrientation", 1.into())])),
        ("orientation 2", dictionary([("interfaceOrientation", 2.into())])),
        ("orientation 3", dictionary([("interfaceOrientation", 3.into())])),
        ("orientation 4", dictionary([("interfaceOrientation", 4.into())])),
        ("orientation 9", dictionary([("interfaceOrientation", 9.into())])),
        ("orientation missing", dictionary([("other", 1.into())])),
    ] {
        let done = exchange(name, with(vec![message]), async |s| {
            let mut client = SpringBoardServicesClient::from_stream(Box::new(s) as Stream).await.map_err(text)?;
            Ok(json!(client.get_interface_orientation().await.map_err(text)? as u8))
        });
        all.push(done.await);
    }
    all
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let names = json!([
        AppServiceClient::<Stream>::rsd_service_name(), ScreenCaptureServiceClient::<Stream>::rsd_service_name(), IndigoHidClient::<Stream>::rsd_service_name(),
        UniversalHidServiceClient::<Stream>::rsd_service_name(), PasteboardServiceClient::<Stream>::rsd_service_name(),
        InstallationProxyClient::rsd_service_name(), SpringBoardServicesClient::rsd_service_name(),
    ]);
    let all = json!({
        "names": [{ "names": names }], "processes": processes().await, "signals": signals().await, "calls": calls().await, "screenshots": screenshots().await,
        "reports": reports(), "hands": hands().await, "clipboard": clipboard().await, "older": older().await,
    });
    println!("{}", serde_json::to_string_pretty(&all).unwrap());
}
