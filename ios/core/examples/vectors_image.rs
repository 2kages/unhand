//! What the Rust code does with Apple's developer image, for the tests of the Swift port (`ios/PhoneCore`, `PhoneImage`):
//!
//!     cargo run --example vectors_image > ../PhoneCore/Tests/PhoneImageTests/Vectors/image.json
//!
//! With the path of a folder that has Apple's own `BuildManifest.plist`, it uses that instead of the made-up one below.

use base64::{Engine, engine::general_purpose::STANDARD};
use idevice::{
    cryptexd::{Cryptex1Assets, CryptexInstallRequest, CryptexdClient, unwrap_nonce},
    darwin_errno::describe_errno,
    tss::{TSSRequest, select_cryptex_build_identity},
    xpc::{Dictionary as XpcDictionary, XPCObject},
};
use plist::{Dictionary, Value};
use serde_json::{Value as Json, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream, duplex};

const UUID: &str = "00112233-4455-6677-8899-AABBCCDDEEFF";
const NONCE: [u8; 32] = [0x5a; 32];

/// The same shape as Apple's, with made-up digests.
fn manifest() -> Dictionary {
    let entry = |path: &str, fill: u8, personalize: bool| {
        let mut info = Dictionary::new();
        info.insert("HashMethod".into(), "sha2-384".into());
        info.insert("IsFTAB".into(), false.into());
        info.insert("Path".into(), path.into());
        info.insert("Personalize".into(), personalize.into());
        let mut entry = Dictionary::new();
        entry.insert("Digest".into(), Value::Data(vec![fill; 48]));
        entry.insert("Info".into(), info.into());
        entry.insert("Trusted".into(), true.into());
        Value::Dictionary(entry)
    };
    let mut parts = Dictionary::new();
    parts.insert("Cryptex1,CryptexInfoPlist".into(), entry("Image.dmg.cryptex_info", 1, true));
    parts.insert("Cryptex1,GenericDmg".into(), entry("Image.dmg", 2, false));
    parts.insert("Cryptex1,GenericTrustCache".into(), entry("Image.dmg.trustcache", 3, true));
    parts.insert("Cryptex1,GenericVolume".into(), entry("Image.dmg.root_hash", 4, true));
    // Left out of the request: not of a cryptex, not a dictionary, and one that does not say whether it is personal.
    parts.insert("LoadableTrustCache".into(), entry("Firmware/other.trustcache", 5, true));
    parts.insert("Cryptex1,Odd".into(), "odd".into());
    parts.insert("Cryptex1,Bare".into(), Value::Dictionary(Dictionary::from_iter([("Digest".to_string(), Value::Data(vec![6; 48]))])));

    let mut info = Dictionary::new();
    info.insert("BuildNumber".into(), "27C47".into());
    info.insert("Variant".into(), "iOS Customer Developer Disk Image Cryptex".into());
    let mut identity = Dictionary::new();
    identity.insert("Ap,SDKPlatform".into(), "none".into());
    identity.insert("Ap,TargetType".into(), "ioscryptex".into());
    identity.insert("Cryptex1,ChipID".into(), "0xFF10".into());
    identity.insert("Cryptex1,NonceDomain".into(), 4.into());
    identity.insert("Cryptex1,PreauthorizationVersion".into(), "39.999.999.0.0,0".into());
    identity.insert("Cryptex1,ProductClass".into(), "0xF2".into());
    identity.insert("Cryptex1,SubType".into(), 2.into());
    identity.insert("Cryptex1,Type".into(), 3.into());
    identity.insert("Cryptex1,UseProductClass".into(), true.into());
    identity.insert("Cryptex1,Version".into(), "39.999.999.0.0,0".into());
    identity.insert("Info".into(), info.into());
    identity.insert("Manifest".into(), parts.into());
    identity.insert("ProductMarketingVersion".into(), "1.0".into());
    identity.insert("UniqueBuildID".into(), Value::Data(vec![7; 20]));

    let mut other = Dictionary::new();
    other.insert("ApBoardID".into(), "0x0C".into());
    other.insert("Info".into(), Value::Dictionary(Dictionary::from_iter([("Variant".to_string(), Value::from("Customer iOS Developer PDI"))])));
    Dictionary::from_iter([("BuildIdentities".to_string(), Value::Array(vec![other.into(), identity.into()]))])
}

fn xml(value: Value) -> String {
    let mut out = Vec::new();
    value.to_writer_xml(&mut out).unwrap();
    String::from_utf8(out).unwrap()
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// From `ddi::request`: the lines between the phone's answers and the request.
fn request(identity: &Dictionary, chip: &Dictionary, nonce: &[u8]) -> Result<String, String> {
    let mut tags = TSSRequest::new();
    tags.insert("@UUID", UUID);
    tags.add_cryptex1_tags(identity, chip, nonce).map_err(|e| e.to_string())?;
    let parts = identity.get("Manifest").and_then(Value::as_dictionary).ok_or("manifest")?;
    let own = ["@HostPlatformInfo", "@VersionInfo", "@UUID", "@Cryptex1,Ticket", "Cryptex1,Nonce", "Cryptex1,ProductionMode", "Cryptex1,UDID"];
    let keys = own.into_iter().chain(identity.keys().map(String::as_str)).chain(parts.keys().map(String::as_str));
    let body: Dictionary = keys.filter_map(|key| Some((key.to_string(), tags.remove(key)?))).collect();
    Ok(xml(body.into()))
}

/// From `ddi::ticket`.
fn ticket(answer: &[u8]) -> Result<Vec<u8>, String> {
    let text = String::from_utf8_lossy(answer);
    let (status, list) = text.split_once("&REQUEST_STRING=").ok_or_else(|| format!("Apple: {}", text.chars().take(120).collect::<String>()))?;
    let list: Dictionary = plist::from_bytes(list.trim().as_bytes()).map_err(|_| format!("Apple: {status}"))?;
    let ticket = list.get("Cryptex1,Ticket").or_else(|| list.get("ApImg4Ticket")).and_then(Value::as_data);
    Ok(ticket.ok_or_else(|| format!("Apple: {status}"))?.to_vec())
}

/// What came out: `ok` or `error`.
fn told<T: Into<Json>, E: ToString>(result: Result<T, E>) -> (&'static str, Json) {
    match result {
        Ok(value) => ("ok", value.into()),
        Err(why) => ("error", why.to_string().into()),
    }
}

fn with(mut case: Json, (key, value): (&'static str, Json)) -> Json {
    case[key] = value;
    case
}

fn chip(production: XPCObject) -> XpcDictionary {
    XpcDictionary::from_iter([
        ("img4_chip_bord".to_string(), XPCObject::UInt64(0x0c)),
        ("img4_chip_chip".to_string(), XPCObject::UInt64(0x8150)),
        ("img4_chip_ecid".to_string(), XPCObject::UInt64(0x0011_2233_4455_6677)),
        ("img4_chip_cpro".to_string(), production),
    ])
}

fn requests(identity: &Dictionary) -> Vec<Json> {
    let mut cases = Vec::new();
    let mut add = |name: &str, identity: Dictionary, chip: Dictionary| {
        let result = told(request(&identity, &chip, &NONCE));
        cases.push(with(json!({ "name": name, "identity": xml(identity.into()), "chip": xml(chip.into()) }), result));
    };
    let plain = |production| XPCObject::Dictionary(chip(production)).to_plist().into_dictionary().unwrap();
    let good = plain(XPCObject::Bool(true));
    let changed = |key: &str, value: Option<Value>| {
        let mut identity = identity.clone();
        match value {
            Some(value) => drop(identity.insert(key.into(), value)),
            None => drop(identity.remove(key)),
        }
        identity
    };
    add("a phone", identity.clone(), good.clone());
    add("not for production", identity.clone(), plain(XPCObject::Bool(false)));
    add("production as 1", identity.clone(), plain(XPCObject::Int64(1)));
    add("production as 0", identity.clone(), plain(XPCObject::UInt64(0)));
    add("production as text", identity.clone(), plain(XPCObject::String("yes".into())));
    add("production as -1", identity.clone(), plain(XPCObject::Int64(-1)));
    add("large numbers", identity.clone(), {
        let mut chip = good.clone();
        chip.insert("img4_chip_ecid".into(), u64::MAX.into());
        chip
    });
    add("no ecid", identity.clone(), {
        let mut chip = good.clone();
        chip.remove("img4_chip_ecid");
        chip
    });
    add("a signed ecid", identity.clone(), {
        let mut chip = good.clone();
        chip.insert("img4_chip_ecid".into(), (-5).into());
        chip
    });
    add("numbers as numbers", changed("Cryptex1,ChipID", Some(0xff10.into())), good.clone());
    add("numbers in tens", changed("Cryptex1,ChipID", Some("4660".into())), good.clone());
    add("no number", changed("Cryptex1,ChipID", Some("0xGG".into())), good.clone());
    add("a yes for a number", changed("Cryptex1,ChipID", Some(true.into())), good.clone());
    add("a number below zero", changed("Cryptex1,ChipID", Some((-1).into())), good.clone());
    add("no type", changed("Cryptex1,Type", None), good.clone());
    add("a list of tags", changed("Cryptex1,UniqueTagList", Some(Value::Data(vec![9]))), good.clone());
    add("no parts", changed("Manifest", None), good.clone());
    let mut parts = identity["Manifest"].as_dictionary().unwrap().clone();
    parts["Cryptex1,GenericVolume"].as_dictionary_mut().unwrap().remove("Digest");
    add("no digest", changed("Manifest", Some(parts.into())), good.clone());
    cases
}

/// One HTTP/2 frame.
fn frame(kind: u8, flags: u8, stream: u32, body: &[u8]) -> Vec<u8> {
    let mut out = (body.len() as u32).to_be_bytes()[1..].to_vec();
    out.extend([kind, flags]);
    out.extend(stream.to_be_bytes());
    out.extend(body);
    out
}

fn message(flags: u32, id: u64, body: Option<XPCObject>) -> Vec<u8> {
    let body = body.map(|b| b.encode().unwrap()).unwrap_or_default();
    let mut out = 0x29b0_0b92_u32.to_le_bytes().to_vec();
    out.extend(flags.to_le_bytes());
    out.extend((body.len() as u64).to_le_bytes());
    out.extend(id.to_le_bytes());
    out.extend(body);
    out
}

/// What the phone says first: room to send, and two empty messages.
fn hello() -> Vec<u8> {
    let settings = [&[0, 3][..], &100_u32.to_be_bytes(), &[0, 4], &0x10_0000_u32.to_be_bytes()].concat();
    let mut out = frame(4, 0, 0, &settings);
    out.extend(frame(8, 0, 0, &0x10_0000_u32.to_be_bytes()));
    out.extend(frame(4, 1, 0, &[]));
    out.extend(frame(1, 4, 1, &[]));
    out.extend(frame(0, 0, 1, &message(1, 0, Some(XPCObject::Dictionary(XpcDictionary::new())))));
    out.extend(frame(1, 4, 3, &[]));
    out.extend(frame(0, 0, 3, &message(0x0040_0001, 0, None)));
    out
}

/// The phone's side: says hello, takes the frames, and answers when all of the call is there. Gives back what it was sent.
async fn phone(mut line: DuplexStream, answer: Vec<u8>, last: Option<u32>) -> Vec<u8> {
    line.write_all(&hello()).await.unwrap();
    let mut all = vec![0; 24];
    line.read_exact(&mut all).await.unwrap();
    let mut answer = Some(answer);
    loop {
        let mut head = [0; 9];
        if line.read_exact(&mut head).await.is_err() {
            return all;
        }
        let mut body = vec![0; u32::from_be_bytes([0, head[0], head[1], head[2]]) as usize];
        line.read_exact(&mut body).await.unwrap();
        let stream = u32::from_be_bytes([head[5], head[6], head[7], head[8]]);
        // The end of the last file, or a message that wants an answer.
        let whole = match last {
            Some(last) => head[3] == 0 && head[4] == 1 && stream == last,
            None => head[3] == 0 && stream == 1 && u32::from_le_bytes([body[4], body[5], body[6], body[7]]) & 0x1_0000 != 0,
        };
        all.extend(head);
        all.extend(body);
        if whole && let Some(answer) = answer.take() {
            line.write_all(&answer).await.unwrap();
        }
    }
}

fn answer(body: XPCObject) -> Vec<u8> {
    frame(0, 0, 3, &message(0x0002_0101, 1, Some(body)))
}

/// What our side sends apart from saying that it took the phone's frames, which may come at any point.
fn without_receipts(sent: &[u8]) -> Vec<u8> {
    let (mut out, mut rest, mut windows) = (sent[..24].to_vec(), &sent[24..], 0);
    while !rest.is_empty() {
        let (one, after) = rest.split_at(9 + u32::from_be_bytes([0, rest[0], rest[1], rest[2]]) as usize);
        let receipt = match one[3] {
            4 => one[4] == 1,
            8 => std::mem::replace(&mut windows, 1) > 0, // the first is part of our hello
            _ => false,
        };
        if !receipt {
            out.extend(one);
        }
        rest = after;
    }
    out
}

enum Call {
    Chip,
    Installed,
    Nonce(u64),
    Install(CryptexInstallRequest),
}

async fn exchange(name: &str, call: Call, body: XPCObject) -> Json {
    let (ours, theirs) = duplex(1 << 22);
    let last = matches!(call, Call::Install(_)).then_some(13);
    let mut reply = Vec::new();
    if last.is_some() {
        // The phone resets the streams of files it has taken.
        [5, 7, 9, 11, 13].into_iter().for_each(|stream| reply.extend(frame(3, 0, stream, &[0; 4])));
    }
    reply.extend(answer(body));
    let phone = tokio::spawn(phone(theirs, reply.clone(), last));
    let client = CryptexdClient::new(ours).await.unwrap();
    let result = match call {
        Call::Chip => told(client.read_personalization_identifiers().await.map(|d| xml(d.into()))),
        Call::Installed => told(client.copy_installed().await.map(|all| all.iter().map(|c| format!("{} {}", c.identifier, c.version)).collect::<Vec<_>>())),
        Call::Nonce(domain) => told(client.cryptex_nonce(domain).await.map(|n| hex(&n))),
        Call::Install(request) => told(client.install(request).await.map(|()| "")),
    };
    let sent = without_receipts(&phone.await.unwrap());
    let digest = hex(ring::digest::digest(&ring::digest::SHA256, &sent).as_ref());
    let case = json!({ "name": name, "answer": STANDARD.encode(reply), "sent_sha256": digest, "sent_length": sent.len() });
    with(if sent.len() < 1 << 14 { with(case, ("sent", STANDARD.encode(&sent).into())) } else { case }, result)
}

fn object<const N: usize>(entries: [(&str, XPCObject); N]) -> XPCObject {
    XPCObject::Dictionary(entries.into_iter().map(|(key, value)| (key.to_string(), value)).collect())
}

fn nonce_blob(nonce: &[u8]) -> Vec<u8> {
    [&[1, 0], nonce, &[0; 16], &(nonce.len() as u32).to_le_bytes()].concat()
}

async fn exchanges(identity: &Dictionary) -> Vec<Json> {
    let text = |t: &str| XPCObject::String(t.into());
    let failed = |code| object([("error", XPCObject::Int64(code))]);
    let cryptex = |name: &str| object([("remote-cryptex-identifier", text(name)), ("remote-cryptex-version", text("27.3.47.0"))]);
    let listed = |all| object([("error", XPCObject::Int64(0)), ("argv", object([("remote-cryptex-array", XPCObject::Array(all))]))]);
    let install = |size: usize| {
        let assets = Cryptex1Assets::from_parts((0..size).map(|i| (i % 251) as u8).collect(), vec![2; 1983], vec![3; 428], vec![4; 229], identity.clone());
        let properties = assets.cryptex1_properties().unwrap();
        Call::Install(CryptexInstallRequest::new(assets.image, assets.trustcache, vec![5; 3000], assets.info, assets.volumehash, properties))
    };
    let error = object([
        ("cferr_domain", text("com.apple.security.cryptex")),
        ("cferr_code", XPCObject::Int64(11)),
        ("cferr_userinfo", object([("NSLocalizedDescription", text("The nonce is not the one of this phone."))])),
    ]);
    vec![
        exchange("chip", Call::Chip, object([("argv", XPCObject::Dictionary(chip(XPCObject::Bool(true))))])).await,
        exchange("chip, no answer in it", Call::Chip, object([("error", XPCObject::Int64(0))])).await,
        exchange("chip, refused", Call::Chip, failed(1)).await,
        exchange("chip, refused with an unknown number", Call::Chip, failed(4000)).await,
        exchange("installed", Call::Installed, listed(vec![cryptex("com.example.other"), object([("remote-cryptex-identifier", text("x"))]), cryptex("com.apple.MobileAsset.DDI")])).await,
        exchange("installed, none", Call::Installed, listed(vec![])).await,
        exchange("installed, no list", Call::Installed, object([("error", XPCObject::Int64(0))])).await,
        exchange("nonce", Call::Nonce(4), object([("error", XPCObject::Int64(0)), ("argv", object([("nonce", XPCObject::Data(nonce_blob(&NONCE)))]))])).await,
        exchange("nonce, none", Call::Nonce(4), object([("argv", object([("other", XPCObject::Bool(true))]))])).await,
        exchange("install", install(1000), object([("error", XPCObject::Int64(0))])).await,
        exchange("install, large", install(200_000), object([("error", XPCObject::Int64(0))])).await,
        exchange("install, refused", install(1000), object([("cferr", error), ("error", XPCObject::Int64(11))])).await,
    ]
}

#[tokio::main]
async fn main() {
    let manifest = match std::env::args().nth(1) {
        Some(folder) => plist::from_file(std::path::Path::new(&folder).join("BuildManifest.plist")).unwrap(),
        None => manifest(),
    };
    let identity = select_cryptex_build_identity(&manifest).unwrap().clone();

    let nonces: Vec<Json> = [nonce_blob(&NONCE), nonce_blob(&[]), vec![0; 5], vec![0; 6], [&[0, 0, 9][..], &2_u32.to_le_bytes()].concat(), [&[0, 0, 9][..], &6_u32.to_le_bytes()].concat(), vec![0xff; 12]]
        .iter()
        .map(|blob| with(json!({ "blob": hex(blob) }), told(unwrap_nonce(blob).map(|n| hex(&n)))))
        .collect();

    let list = |key: &str| format!("<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>{key}</key><data>AQID</data></dict></plist>");
    let tickets: Vec<Json> = [
        format!("STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING={}\n", list("Cryptex1,Ticket")),
        format!("STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING={}", list("ApImg4Ticket")),
        format!("STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING={}", list("Other")),
        "STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING=nonsense".into(),
        "STATUS=94&MESSAGE=This device isn't eligible for the requested build.".into(),
        format!("<html>{}</html>", "é".repeat(200)),
        String::new(),
    ]
    .iter()
    .map(|answer| with(json!({ "answer": answer }), told(ticket(answer.as_bytes()).map(|t| hex(&t)))))
    .collect();

    let all = json!({
        "manifest": STANDARD.encode(xml(manifest.into())),
        "identity": xml(identity.clone().into()),
        "uuid": UUID,
        "nonce": hex(&NONCE),
        "requests": requests(&identity),
        "nonces": nonces,
        "tickets": tickets,
        "errors": (0..110).map(describe_errno).collect::<Vec<_>>(),
        "hello": STANDARD.encode(hello()),
        "exchanges": exchanges(&identity).await,
    });
    println!("{}", serde_json::to_string_pretty(&all).unwrap());
}
