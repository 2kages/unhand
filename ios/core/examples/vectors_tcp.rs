//! What the Swift TCP (`ios/PhoneCore/Sources/PhoneTcp`) is held against: packets built by `jktcp`, and what its stack
//! answers to a peer that follows a script.
//!
//!     cargo run --example vectors_tcp > ../PhoneCore/Tests/PhoneTcpTests/Vectors/tcp.json
//!
//! `vectors_tcp peer <port> <count>` is a live `jktcp` for the Swift tests: it takes one connection on 127.0.0.1, reads
//! and writes IP packets on it, and serves `count` connections over them (see `serve`).

use std::{net::{IpAddr, Ipv6Addr}, time::Duration};

use idevice::tcp::{adapter::Adapter, handle::StreamHandle, packets::{Ipv6Packet, ProtocolNumber, TcpFlags, TcpPacket}};
use serde_json::{Value, json};
use tokio::{io::{AsyncReadExt, AsyncWriteExt, DuplexStream}, time::timeout};

const OWN: Ipv6Addr = Ipv6Addr::new(0xfd12, 0x3456, 0x789a, 0, 0, 0, 0, 1);
const PEER: Ipv6Addr = Ipv6Addr::new(0xfd12, 0x3456, 0x789a, 0, 0, 0xffff, 0xfffe, 2);
const PORT: u16 = 58783;
/// The first number of the scripted peer: near the end, so that counting goes past zero.
const ISN: u32 = u32::MAX - 3;

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

fn pattern(from: usize, count: usize) -> Vec<u8> {
    (from..from + count).map(|i| (i ^ (i >> 8) ^ (i >> 16)) as u8).collect()
}

#[tokio::main]
async fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().is_some_and(|a| a == "peer") {
        return peer(args[1].parse().unwrap(), args[2].parse().unwrap()).await;
    }
    println!("{}", serde_json::to_string_pretty(&json!({ "packets": packets(), "traces": traces().await })).unwrap());
}

fn packets() -> Vec<Value> {
    let options: [&[u8]; 4] = [&[], &[3, 3, 8], &[2, 4, 4, 196, 1, 3, 3, 6], &[1]];
    let mut all = Vec::new();
    for (n, count) in [0usize, 1, 2, 3, 4, 5, 7, 255, 256, 1220, 1221, 15940].into_iter().enumerate() {
        let n32 = n as u32;
        let (own, to, seq, ack) = (40000 + n as u16 * 999, 1 + n as u16 * 5000, 0xffff_fff0u32.wrapping_add(n32 * 7), 0x8000_0000 - n32);
        let (flags, window, options) = ((1u8 << (n % 6)) | 0x10, 65534 - n as u16 * 4000, options[n % 4]);
        let payload = if n % 3 == 2 { vec![0xff; count] } else { pattern(n, count) };
        let segment = TcpPacket::create(IpAddr::V6(OWN), IpAddr::V6(PEER), own, to, seq, ack, TcpFlags::from_byte(flags), window, options, &payload);
        all.push(json!({ "from": own, "to": to, "seq": seq, "ack": ack, "flags": flags, "window": window, "options": hex(options),
            "payload": hex(&payload), "packet": hex(&Ipv6Packet::create(OWN, PEER, ProtocolNumber::Tcp, 255, &segment)) }));
    }
    all
}

/// One step of a script. Numbers count from the first number of the side they belong to.
#[derive(Clone)]
enum Step {
    /// The peer sends: seq, ack, flags, window, options, payload.
    In(u32, u32, u8, u16, &'static [u8], Vec<u8>),
    /// The app writes.
    Write(Vec<u8>),
    /// Nobody does anything for so many milliseconds.
    Wait(u64),
    /// The app lets the stream go.
    Drop,
}

const FIN: u8 = 1;
const SYN: u8 = 2;
const RST: u8 = 4;
const PSH: u8 = 8;
const ACK: u8 = 16;

async fn traces() -> Vec<Value> {
    use Step::*;
    let hello = |window, options| In(0, 1, SYN | ACK, window, options, vec![]);
    let scripts: Vec<(&str, Vec<Step>)> = vec![
        ("order", vec![
            hello(65535, &[2, 4, 4, 196, 1, 3, 3, 6]),
            In(1, 1, PSH | ACK, 2048, &[], pattern(0, 5)),
            In(1, 1, PSH | ACK, 2048, &[], pattern(0, 5)), // again
            In(11, 1, PSH | ACK, 2048, &[], pattern(10, 5)), // too early
            In(3, 1, PSH | ACK, 2048, &[], pattern(2, 9)), // overlaps
            In(11, 1, ACK, 2048, &[], vec![]), // keep-alive
            In(12, 1, ACK, 2048, &[], vec![]), // nothing new
            In(20, 1, FIN | ACK, 2048, &[], vec![]), // an end too early
            In(12, 1, FIN | PSH | ACK, 2048, &[], pattern(11, 4)),
        ]),
        ("window", vec![
            hello(2048, &[]),
            Write(pattern(0, 3000)), // 1220 + 828, the rest waits
            In(1, 1221, ACK, 100, &[], vec![]), // less room than is on its way
            In(1, 2049, ACK, 0, &[], vec![]),
            In(1, 2049, ACK, 500, &[], vec![]),
            In(1, 2549, ACK, 5000, &[], vec![]),
            In(1, 3001, ACK, 5000, &[], vec![]),
            Drop,
        ]),
        ("scale", vec![hello(1, &[1, 3, 3, 9]), Write(pattern(0, 600)), In(1, 513, ACK, 1, &[], vec![]), In(1, 601, RST, 0, &[], vec![])]),
        ("again", vec![hello(65535, &[]), Write(pattern(0, 1500)), Wait(350), In(1, 1221, ACK, 65535, &[], vec![]), In(1, 1501, ACK, 65535, &[], vec![])]),
        ("refused", vec![In(0, 1, RST | ACK, 0, &[], vec![])]),
        ("silent", vec![Wait(600), hello(65535, &[])]),
    ];
    let mut all = Vec::new();
    for (name, script) in scripts {
        all.push(json!({ "name": name, "steps": trace(script).await }));
    }
    all
}

/// Everything our stack sends until it is silent for a while, with what is random or follows from it taken out: port,
/// numbers counted from the first, checksum.
async fn sent(wire: &mut DuplexStream, isn: &mut Option<u32>, port: &mut u16, first: u64) -> Vec<String> {
    let mut all = Vec::new();
    let mut patience = first;
    loop {
        let mut packet = vec![0; 40];
        match timeout(Duration::from_millis(patience), wire.read_exact(&mut packet)).await { Ok(Ok(_)) => {} _ => return all }
        packet.resize(40 + u16::from_be_bytes([packet[4], packet[5]]) as usize, 0);
        wire.read_exact(&mut packet[40..]).await.unwrap();
        let tcp = TcpPacket::parse(&packet[40..]).unwrap();
        *port = tcp.source_port;
        let isn = *isn.get_or_insert(tcp.sequence_number);
        packet[40..42].fill(0);
        packet[44..48].copy_from_slice(&tcp.sequence_number.wrapping_sub(isn).to_be_bytes());
        packet[56..58].fill(0);
        all.push(hex(&packet));
        patience = first.min(60);
    }
}

async fn trace(script: Vec<Step>) -> Vec<Value> {
    let (ours, mut wire) = tokio::io::duplex(1 << 20);
    let mut handle = Adapter::new(Box::new(ours), IpAddr::V6(OWN), IpAddr::V6(PEER)).to_async_handle();
    let mut connecting = Some(tokio::spawn(async move { (handle.connect(PORT).await, handle) }));
    let (mut isn, mut port, mut kept, mut stream) = (None, 0, None, None::<StreamHandle>);
    let mut all = vec![json!({ "do": "connect", "out": sent(&mut wire, &mut isn, &mut port, 60).await })];
    for step in script {
        let mut patience = 60;
        let mut told = match step {
            Step::In(seq, ack, flags, window, options, payload) => {
                let (theirs, ours) = (ISN.wrapping_add(seq), isn.unwrap().wrapping_add(ack));
                let tcp = TcpPacket::create(IpAddr::V6(PEER), IpAddr::V6(OWN), PORT, port, theirs, ours, TcpFlags::from_byte(flags), window, options, &payload);
                wire.write_all(&Ipv6Packet::create(PEER, OWN, ProtocolNumber::Tcp, 64, &tcp)).await.unwrap();
                json!({ "do": "in", "seq": theirs, "ack": ack, "flags": flags, "window": window, "options": hex(options), "payload": hex(&payload) })
            }
            Step::Write(data) => {
                let stream = stream.as_mut().unwrap();
                stream.write_all(&data).await.unwrap();
                json!({ "do": "write", "data": hex(&data) })
            }
            Step::Wait(ms) => {
                patience = ms;
                json!({ "do": "wait", "ms": ms })
            }
            Step::Drop => {
                stream = None;
                json!({ "do": "drop" })
            }
        };
        told["out"] = sent(&mut wire, &mut isn, &mut port, patience).await.into();
        if connecting.as_ref().is_some_and(|c| c.is_finished()) {
            let (made, handle) = connecting.take().unwrap().await.unwrap();
            told["connected"] = made.is_ok().into();
            (stream, kept) = (made.ok(), Some(handle));
        }
        all.push(told);
    }
    drop(kept);
    all
}

/// The other end of what `RustTests.swift` does.
async fn peer(port: u16, count: u16) {
    let listener = tokio::net::TcpListener::bind(("127.0.0.1", port)).await.unwrap();
    let (socket, _) = listener.accept().await.unwrap();
    let mut handle = Adapter::new(Box::new(socket), IpAddr::V6(PEER), IpAddr::V6(OWN)).to_async_handle();
    let mut all = Vec::new();
    // `jktcp` can only call, not be called: the test joins its calls to the Swift ones.
    for n in 0..count {
        let stream = handle.connect(1000 + n).await.expect("connect");
        all.push(tokio::spawn(serve(stream)));
    }
    for one in all {
        one.await.unwrap();
    }
    tokio::time::sleep(Duration::from_millis(500)).await;
}

/// First comes a letter and a count of eight bytes: `e` sends that many bytes back as they come, `s` sends as many of the
/// pattern and lets go, `r` reads them, checks them and answers `k`.
async fn serve(mut stream: StreamHandle) {
    let what = stream.read_u8().await.unwrap();
    let count = stream.read_u64().await.unwrap() as usize;
    let mut buffer = vec![0; 32768];
    let mut done = 0;
    while done < count {
        if what == b's' {
            let part = pattern(done, buffer.len().min(count - done));
            stream.write_all(&part).await.unwrap();
            stream.flush().await.unwrap();
            done += part.len();
            continue;
        }
        let n = stream.read(&mut buffer).await.expect("read");
        if what == b'r' {
            assert_eq!(buffer[..n], pattern(done, n), "at {done}");
        } else {
            stream.write_all(&buffer[..n]).await.unwrap();
        }
        done += n;
    }
    if what == b'r' {
        stream.write_all(b"k").await.unwrap();
    }
    stream.flush().await.unwrap();
    // What is still queued for want of a window goes with the stream, so wait until the other side has ended it.
    let _ = stream.read(&mut buffer).await;
}
