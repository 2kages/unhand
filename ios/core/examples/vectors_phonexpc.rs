//! What idevice makes of XPC objects, HTTP/2 frames and whole exchanges, for the tests of the Swift code that does the same:
//! cargo run --example vectors_phonexpc > ../PhoneCore/Tests/PhoneXPCTests/Vectors/xpc.json

use std::time::{Duration, UNIX_EPOCH};

use idevice::{
    RemoteXpcClient,
    rsd::RsdHandshake,
    xpc,
    xpc::{Dictionary, XPCMessage, XPCObject},
};
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt, DuplexStream};
use uuid::Uuid;

pub type Client = RemoteXpcClient<DuplexStream>;

pub fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// Bytes that are not the same everywhere.
pub fn pattern(count: usize) -> Vec<u8> {
    (0..count).map(|i| (i * 7 + i / 251) as u8).collect()
}

/// A plist as the Swift tests write down an XPC object.
pub fn plain(value: &plist::Value) -> Value {
    match value {
        plist::Value::Array(all) => all.iter().map(plain).collect(),
        plist::Value::Dictionary(all) => Value::Object(all.iter().map(|(k, v)| (k.clone(), plain(v))).collect()),
        plist::Value::Boolean(v) => json!(v),
        plist::Value::Data(v) => json!(format!("data:{}", hex(v))),
        plist::Value::Date(v) => json!(format!("date:{}", std::time::SystemTime::from(*v).duration_since(UNIX_EPOCH).unwrap().as_nanos())),
        plist::Value::Real(v) => json!(format!("real:{:016x}", v.to_bits())),
        plist::Value::Integer(v) => json!(format!("int:{v}")),
        plist::Value::String(v) => json!(v),
        other => panic!("{other:?}"),
    }
}

pub fn frame(kind: u8, flags: u8, stream: u32, body: &[u8]) -> Vec<u8> {
    let mut out = (body.len() as u32).to_be_bytes()[1..].to_vec();
    out.extend([kind, flags]);
    out.extend(stream.to_be_bytes());
    out.extend(body);
    out
}

pub fn message(flags: u32, object: Option<XPCObject>, id: u64) -> Vec<u8> {
    let mut message = XPCMessage::new(None, object, None);
    message.flags = flags;
    message.encode(id).unwrap()
}

/// What a phone says before it answers.
pub fn greeting() -> Vec<u8> {
    [
        frame(4, 0, 0, &[0, 3, 0, 0, 0, 100, 0, 4, 0, 16, 0, 0]),
        frame(8, 0, 0, &983041u32.to_be_bytes()),
        frame(4, 1, 0, &[]),
        frame(1, 4, 1, &[]),
        frame(0, 0, 1, &message(1, Some(Dictionary::new().into()), 0)),
        frame(1, 4, 3, &[]),
        frame(0, 0, 3, &message(0x400001, None, 0)),
    ]
    .concat()
}

/// A message on a stream, in frames of at most `size`.
pub fn answer(stream: u32, object: XPCObject, size: usize) -> Vec<u8> {
    message(0x20101, Some(object), 1).chunks(size).flat_map(|part| frame(0, 0, stream, part)).collect()
}

/// Lets `work` talk to a phone that says `inbound` and then nothing more.
pub async fn exchange<F: Future<Output = Result<Value, String>>>(name: &str, inbound: Vec<u8>, work: impl FnOnce(DuplexStream) -> F) -> Value {
    let (ours, mut phone) = tokio::io::duplex(1 << 24);
    phone.write_all(&inbound).await.unwrap();
    phone.shutdown().await.unwrap();
    let result = work(ours).await;
    let mut written = Vec::new();
    phone.read_to_end(&mut written).await.unwrap();
    let mut out = json!({ "name": name, "inbound": hex(&inbound) });
    if written.len() < 20_000 {
        out["written"] = json!(hex(&written));
    } else {
        out["count"] = json!(written.len());
        out["sha256"] = json!(hex(ring::digest::digest(&ring::digest::SHA256, &written).as_ref()));
    }
    match result {
        Ok(answer) => out["answer"] = answer,
        Err(why) => out["error"] = json!(why),
    }
    out
}

pub async fn opened(stream: DuplexStream) -> Result<Client, String> {
    let mut client = Client::new(stream).await.map_err(|e| e.to_string())?;
    client.do_handshake().await.map_err(|e| e.to_string())?;
    Ok(client)
}

fn objects() -> Vec<(&'static str, XPCObject)> {
    let id = Uuid::from_bytes(*b"\x00\x11\x22\x33\x44\x55\x66\x77\x88\x99\xaa\xbb\xcc\xdd\xee\xff");
    vec![
        ("null", XPCObject::Null),
        ("true", xpc!(true)),
        ("false", xpc!(false)),
        ("int64", XPCObject::Int64(-2)),
        ("int64 max", XPCObject::Int64(i64::MAX)),
        ("uint64", XPCObject::UInt64(258)),
        ("uint64 max", XPCObject::UInt64(u64::MAX)),
        ("double", XPCObject::Double(-1234.5678)),
        ("date", XPCObject::Date(UNIX_EPOCH + Duration::from_nanos(1_798_675_200_123_456_789))),
        ("uuid", XPCObject::Uuid(id)),
        ("string 0", xpc!("")),
        ("string 1", xpc!("a")),
        ("string 2", xpc!("ab")),
        ("string 3", xpc!("abc")),
        ("string 4", xpc!("abcd")),
        ("string unicode", xpc!("Máy ảnh 📷")),
        ("data 0", XPCObject::Data(vec![])),
        ("data 1", XPCObject::Data(vec![1])),
        ("data 3", XPCObject::Data(vec![1, 2, 3])),
        ("data 4", XPCObject::Data(vec![1, 2, 3, 4])),
        ("data 5", XPCObject::Data(vec![1, 2, 3, 4, 5])),
        ("empty dictionary", Dictionary::new().into()),
        ("empty array", XPCObject::Array(vec![])),
        ("nested", xpc!({
            "z": 1i64,
            "yy": 2u64,
            "xxx": [true, "two", { "three": 3.0 }],
            "wwww": { "id": id, "none": XPCObject::Null, "bytes": vec![9u8, 8, 7] },
            "a": Vec::<&str>::new(),
        })),
        ("file transfer", xpc!({ "image": XPCObject::FileTransfer { msg_id: 3, data: Box::new(xpc!({ "s": 70000u64 })) }, "after": true })),
    ]
}

fn malformed() -> Vec<(&'static str, Vec<u8>)> {
    let whole = xpc!({ "key": "value" }).encode().unwrap();
    let with = |at: usize, byte: u8| {
        let mut bad = whole.clone();
        bad[at] = byte;
        bad
    };
    vec![
        ("magic", with(0, 0)),
        ("version", with(4, 6)),
        ("type", with(8, 1)),
        ("text without an end", with(whole.len() - 3, 1)),
        ("text that ends early", with(whole.len() - 6, 0)),
        ("text that is not UTF-8", with(whole.len() - 6, 0xff)),
    ]
}

async fn exchanges() -> Vec<Value> {
    let text = |e: idevice::IdeviceError| e.to_string();
    let long = xpc!({ "CoreDevice.output": { "image": pattern(20_000), "n": 5u64, "m": -5i64, "id": Uuid::nil(), "none": XPCObject::Null } });
    let mut all = vec![
        exchange("opening", vec![], async |s| opened(s).await.map(|_| Value::Null)).await,
        exchange("who we are", vec![], async |s| {
            let mut client = opened(s).await?;
            client.send_device_handshake_with_uuid(Uuid::from_u128(0x00112233445566778899aabbccddeeff)).await.map_err(text)?;
            Ok(Value::Null)
        })
        .await,
        exchange("question and answers", [greeting(), answer(3, long.clone(), 16384), answer(1, xpc!({ "pushed": 1i64 }), 7), [
            frame(0, 0, 3, &[message(0x20101, Some(xpc!({ "first": true })), 1), message(1, Some(Dictionary::new().into()), 1), message(0x20101, Some(xpc!(["second"])), 1)].concat()),
        ].concat()].concat(), async |s| {
            let mut client = opened(s).await?;
            client.send_object(xpc!({ "ask": "something" }), true).await.map_err(text)?;
            let mut got = vec![plain(&client.recv().await.map_err(text)?)];
            got.push(plain(&client.recv_root().await.map_err(text)?));
            client.send_object(xpc!({ "tell": "something" }), false).await.map_err(text)?;
            got.push(plain(&client.recv().await.map_err(text)?));
            got.push(plain(&client.recv().await.map_err(text)?));
            Ok(got.into())
        })
        .await,
    ];
    // Files larger than the windows: room comes in small parts, for the connection and for the stream, and once by a setting.
    let room = |stream: u32, more: u32| frame(8, 0, stream, &more.to_be_bytes());
    let inbound = [
        room(0, 10_000), room(0, 10_000), room(5, 5_000), frame(4, 0, 0, &[0, 4, 0, 1, 0x86, 0xa0]), room(0, 90_000),
        frame(3, 0, 5, &[0, 0, 0, 0]), room(0, 1_000_000), room(9, 200_000), frame(3, 0, 7, &[0; 4]), frame(3, 0, 9, &[0; 4]),
        answer(3, xpc!({ "error": 0i64 }), 16384),
    ]
    .concat();
    all.push(
        exchange("files", inbound, async |s| {
            let mut client = opened(s).await?;
            client.send_object(xpc!({ "file": XPCObject::FileTransfer { msg_id: 1, data: Box::new(xpc!({ "s": 90_000u64 })) } }), true).await.map_err(text)?;
            for (id, count) in [(1, 90_000), (2, 0), (3, 180_000)] {
                client.send_file_transfer(id, &pattern(count)).await.map_err(text)?;
            }
            Ok(plain(&client.recv().await.map_err(text)?))
        })
        .await,
    );
    let ends = [
        ("closed", vec![]),
        ("closed within a frame", frame(0, 0, 3, &[1, 2, 3])[..10].to_vec()),
        ("reset", frame(3, 0, 3, &[0; 4])),
        ("go away", frame(7, 0, 0, b"\0\0\0\x01\0\0\0\x03too much")),
        ("go away without a word", frame(7, 0, 0, &[0; 4])),
        ("unknown frame", frame(6, 0, 0, &[0; 8])),
        ("unknown setting", frame(4, 0, 0, &[0, 5, 0, 0, 0x40, 0])),
        ("short window update", frame(8, 0, 0, &[0, 1])),
        ("not a message", frame(0, 0, 3, &[7; 24])),
    ];
    for (name, end) in ends {
        all.push(exchange(name, [greeting(), end].concat(), async |s| Ok(plain(&opened(s).await?.recv().await.map_err(text)?))).await);
    }
    all
}

async fn handshakes() -> Vec<Value> {
    let service = |port: XPCObject, properties: XPCObject| xpc!({ "Entitlement": "com.apple.some.entitlement", "Port": port, "Properties": properties });
    let services = xpc!({
        "com.apple.coredevice.appservice": service(xpc!("49201"), xpc!({ "UsesRemoteXPC": true, "Features": ["com.apple.coredevice.feature.listprocesses", 5i64, "b"], "ServiceVersion": 1i64 })),
        "com.apple.springboardservices.shim.remote": { "Entitlement": "com.apple.mobile.lockdown.remote.trusted", "Port": "49202" },
        "unsigned version": service(xpc!("1"), xpc!({ "ServiceVersion": 3u64, "UsesRemoteXPC": false })),
        "version as text": service(xpc!("65535"), xpc!({ "ServiceVersion": "3" })),
        "port as a number": service(XPCObject::Int64(49203), xpc!({ "UsesRemoteXPC": true })),
        "port too large": service(xpc!("65536"), xpc!({ "UsesRemoteXPC": true })),
        "no entitlement": { "Port": "49204" },
        "not a dictionary": "no",
    });
    let whole = xpc!({
        "MessageType": "Handshake",
        "MessagingProtocolVersion": 7u64,
        "Properties": { "OSVersion": "27.0", "UniqueChipID": 77u64, "SensitivePropertiesVisible": true, "HardwareModel": XPCObject::Null },
        "Services": services,
        "UUID": Uuid::from_u128(0xffeeddccbbaa99887766554433221100),
    });
    let mut cases = vec![("whole", whole.clone())];
    for (name, key) in [("no services", "Services"), ("no version", "MessagingProtocolVersion"), ("no UUID", "UUID"), ("no properties", "Properties")] {
        let mut part = whole.clone().to_dictionary().unwrap();
        part.shift_remove(key);
        cases.push((name, part.into()));
    }
    let mut all = Vec::new();
    for (name, object) in cases {
        let done = exchange(name, [greeting(), answer(1, object, 500)].concat(), async |s| {
            let rsd = RsdHandshake::new_with_uuid(s, Uuid::from_u128(0x00112233445566778899aabbccddeeff)).await.map_err(|e| e.to_string())?;
            let services = rsd.services.iter().map(|(name, s)| {
                (name.clone(), json!({ "entitlement": s.entitlement, "port": s.port, "usesRemoteXpc": s.uses_remote_xpc, "features": s.features, "serviceVersion": s.service_version }))
            });
            let properties = rsd.properties.iter().map(|(k, v)| (k.clone(), plain(v)));
            Ok(json!({ "services": Value::Object(services.collect()), "protocolVersion": rsd.protocol_version, "uuid": rsd.uuid, "properties": Value::Object(properties.collect()) }))
        });
        all.push(done.await);
    }
    all
}

#[tokio::main(flavor = "current_thread")]
#[allow(dead_code)] // the vectors for the services use the rest of this file
async fn main() {
    let objects: Vec<_> = objects()
        .iter()
        .map(|(name, object)| {
            let bytes = object.encode().unwrap();
            assert_eq!(&XPCObject::decode(&bytes).unwrap(), object);
            json!({ "name": name, "bytes": hex(&bytes), "plain": plain(&object.to_plist()) })
        })
        .collect();
    let malformed: Vec<_> = malformed().iter().map(|(name, bytes)| json!({ "name": name, "bytes": hex(bytes), "error": XPCObject::decode(bytes).unwrap_err().to_string() })).collect();
    let uuids: Vec<_> = ["localhost", "iPhone", "Máy của tôi"].iter().map(|name| json!({ "name": name, "uuid": Uuid::new_v3(&Uuid::NAMESPACE_DNS, name.as_bytes()) .to_string() })).collect();
    let all = json!({ "objects": objects, "malformed": malformed, "uuids": uuids, "exchanges": exchanges().await, "handshakes": handshakes().await });
    println!("{}", serde_json::to_string_pretty(&all).unwrap());
}
