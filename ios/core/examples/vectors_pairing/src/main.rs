//! `vectors`: prints JSON with what the Rust code makes of fixed input.
//! `host`: takes one call as a pairable host. `client PORT FILE`: calls a phone that knows this pairing file, and opens the
//! tunnel. Both print what came out as JSON, for the Swift tests, which play the other side.

use chacha20poly1305::{ChaCha20Poly1305, KeyInit, Nonce, aead::Aead};
use ed25519_dalek::Signer;
use hkdf::Hkdf;
use idevice::remote_pairing::{
    PairableHost, PairableHostInfo, RemotePairingClient, RpPairingFile, RpPairingSocket, RpPairingSocketProvider, compute_auth_tag, connect_tls_psk_tunnel_native,
};
use idevice_srp::{client::SrpClient, groups::G_3072, server::SrpServer};
use plist_macro::plist;
use serde_json::{Value, json};
use sha2::Sha512;
use tokio::{
    io::{AsyncReadExt, AsyncWriteExt},
    net::{TcpListener, TcpStream},
};

pub use idevice::IdeviceError;

#[allow(dead_code)]
mod errors {
    #[derive(Debug, thiserror::Error)]
    pub enum RemotePairingError {
        #[error("unknown {0}")]
        UnknownTlv(u8),
        #[error("malformed")]
        MalformedTlv,
    }
}
#[allow(dead_code)]
mod opack {
    include!(concat!(env!("OUT_DIR"), "/opack.rs"));
}
#[allow(dead_code)]
mod tlv {
    include!(concat!(env!("OUT_DIR"), "/tlv.rs"));
}
#[allow(dead_code)]
mod tls_psk {
    include!(concat!(env!("OUT_DIR"), "/tls_psk.rs"));

    pub fn vectors() -> Vec<serde_json::Value> {
        let (psk, client, server) = ([7u8; 32], [1u8; 32], [2u8; 32]);
        let suites = [(CipherSuite::Aes256CbcSha384, 0x00AF), (CipherSuite::Aes128CbcSha, 0x008C)];
        suites
            .map(|(suite, number)| {
                let master = derive_master_secret(&psk, &client, &server, suite);
                let keys = derive_key_block(&master, &client, &server, suite);
                let records: Vec<_> = [(0, 22, 16), (1, 23, 0), (2, 23, 1), (0x1_0000_0003, 23, 1400), (4, 23, 16384)]
                    .map(|(sequence, kind, size)| {
                        let plain: Vec<u8> = (0..size).map(|i| i as u8).collect();
                        // Sealed with an IV of its own choice, which is the first 16 bytes.
                        serde_json::json!({ "sequence": sequence as u64, "type": kind, "size": size, "sealed": super::hex(&encrypt_record(&keys, sequence, kind, &plain)) })
                    })
                    .into();
                serde_json::json!({
                    "suite": number,
                    "psk": super::hex(&psk), "clientRandom": super::hex(&client), "serverRandom": super::hex(&server),
                    "master": super::hex(&master),
                    "clientMacKey": super::hex(&keys.client_mac_key), "serverMacKey": super::hex(&keys.server_mac_key),
                    "clientKey": super::hex(&keys.client_write_key), "serverKey": super::hex(&keys.server_write_key),
                    "clientFinished": super::hex(&finished_verify_data(&master, b"client finished", b"transcript", suite)),
                    "serverFinished": super::hex(&finished_verify_data(&master, b"server finished", b"transcript", suite)),
                    "records": records,
                })
            })
            .into()
    }
}

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|b| format!("{b:02x}")).collect()
}

/// A stream that keeps what is written.
async fn framed<F: AsyncFnOnce(&mut RpPairingSocket<tokio::io::DuplexStream>)>(device: bool, write: F) -> String {
    let (ours, mut theirs) = tokio::io::duplex(1 << 20);
    let mut socket = if device { RpPairingSocket::new_device(ours) } else { RpPairingSocket::new(ours) };
    write(&mut socket).await;
    drop(socket);
    let mut all = Vec::new();
    theirs.read_to_end(&mut all).await.unwrap();
    hex(&all)
}

async fn vectors() -> Value {
    let long = |n: usize| "x".repeat(n);
    let many: Vec<plist::Value> = (0..20u64).map(|i| i.into()).collect();
    let mut wide = plist::Dictionary::new();
    (0..16u64).for_each(|i| {
        wide.insert(format!("key{i}"), i.into());
    });
    let opack = [
        ("integers", plist::Value::Array([0, 39, 40, 255, 256, 65536, 4294967295, 4294967296, u64::MAX].map(|i: u64| i.into()).into())),
        ("others", plist!([true, false, 1.5, 0.1, ""])),
        ("strings", plist!([long(32), long(33), long(255), long(256)])),
        ("data", plist!([vec![1u8; 32], vec![2u8; 33], vec![3u8; 255], vec![4u8; 256]])),
        ("many", plist::Value::Array(many)),
        ("wide", plist::Value::Dictionary(wide)),
        ("nested", plist!({ "b": { "z": "1", "a": [1u64, "é"] }, "a": {} })),
    ]
    .map(|(name, value)| (name.to_string(), hex(&opack::plist_to_opack(&value)).into()));

    use tlv::{PairingDataComponentType as Type, TLV8Entry};
    let entries = [(Type::State, vec![1]), (Type::PublicKey, vec![9; 255]), (Type::PublicKey, vec![8; 129]), (Type::Separator, vec![]), (Type::AppInfo, vec![5, 6])]
        .map(|(tlv_type, data)| TLV8Entry { tlv_type, data });

    // SRP: both sides, all secrets fixed
    let (user, code, salt, a, b) = (b"Pair-Setup", b"000000", [3u8; 16], [0xA5u8; 32], [0x5Au8; 32]);
    let (client, server) = (SrpClient::<Sha512>::new(&G_3072), SrpServer::<Sha512>::new(&G_3072));
    let verifier = client.compute_verifier(user, code, &salt);
    let (a_public, b_public) = (client.compute_public_ephemeral(&a), server.compute_public_ephemeral(&b, &verifier));
    let at_server = server.process_reply(&b, &verifier, &a_public, user, &salt).unwrap();
    let at_client = client.process_reply(&a, user, code, &salt, &b_public, false).unwrap();
    at_server.verify_client(at_client.proof()).unwrap();
    at_client.verify_server(at_server.proof()).unwrap();

    let key = at_server.key();
    let derive = |salt: Option<&[u8]>, info: &str| {
        let mut out = [0u8; 32];
        Hkdf::<Sha512>::new(salt, key).expand(info.as_bytes(), &mut out).unwrap();
        out
    };
    let derived = [
        ("", "ClientEncrypt-main"),
        ("", "ServerEncrypt-main"),
        ("Pair-Verify-Encrypt-Salt", "Pair-Verify-Encrypt-Info"),
        ("Pair-Setup-Encrypt-Salt", "Pair-Setup-Encrypt-Info"),
        ("Pair-Setup-Accessory-Sign-Salt", "Pair-Setup-Accessory-Sign-Info"),
    ]
    .map(|(salt, info)| json!({ "salt": salt, "info": info, "key": hex(&derive((!salt.is_empty()).then_some(salt.as_bytes()), info)) }));
    let step = derive(Some(b"Pair-Setup-Encrypt-Salt"), "Pair-Setup-Encrypt-Info");
    let sealed = ChaCha20Poly1305::new(&step.into()).encrypt(Nonce::from_slice(b"\0\0\0\0PS-Msg05"), b"who I am".as_slice()).unwrap();

    let mut file = RpPairingFile::generate("Unhand");
    file.e_private_key = ed25519_dalek::SigningKey::from_bytes(&[0x42; 32]);
    file.e_public_key = file.e_private_key.verifying_key();
    let unpaired = String::from_utf8(file.to_bytes()).unwrap();
    file.alt_irk = Some((0..16).collect());

    let mut info = PairableHostInfo::generate("Kitchen é/\"", "Mac17,7");
    info.alt_irk = std::array::from_fn(|i| i as u8);
    let tags = ["", "1234567", "12345678", "2BE6E510-0325-4365-923E-B14C6F57DB3A"].map(|id| json!({ "id": id, "tag": hex(&compute_auth_tag(&info.alt_irk, id)) }));

    json!({
        "opack": Value::Object(opack.into_iter().collect()),
        // Only how it begins, which is where the length is.
        "longString": hex(&opack::plist_to_opack(&long(65536).into())[..8]),
        "longData": hex(&opack::plist_to_opack(&plist::Value::Data(vec![5; 65536]))[..8]),
        "tlv": hex(&tlv::serialize_tlv8(&entries)),
        "frames": {
            "plain": framed(false, async |s| s.send_plain(plist!({ "event": { "_0": { "b/c": "é\n\"", "a": 1, "flag": true, "none": {} } } }), 0).await.unwrap()).await,
            "encrypted": framed(false, async |s| s.send_encrypted((0..=255).collect(), 12).await.unwrap()).await,
            "device": framed(true, async |s| s.send_plain(plist!({ "x": false }), 3).await.unwrap()).await,
        },
        "srp": {
            "salt": hex(&salt), "a": hex(&a), "b": hex(&b), "verifier": hex(&verifier), "aPublic": hex(&a_public), "bPublic": hex(&b_public),
            "clientProof": hex(at_client.proof()), "serverProof": hex(at_server.proof()), "key": hex(key),
        },
        "derived": derived,
        "sealed": { "key": hex(&step), "nonce": "PS-Msg05", "plain": "who I am", "sealed": hex(&sealed) },
        "file": {
            "unpaired": unpaired, "paired": String::from_utf8(file.to_bytes()).unwrap(), "identifier": file.identifier(),
            "publicKey": hex(&file.public_key_bytes()), "privateKey": hex(&file.private_key_bytes()),
            "signature": hex(&file.e_private_key.sign(b"signed").to_bytes()),
        },
        "host": { "name": info.name, "model": info.model, "altIrk": hex(&info.alt_irk), "service": file.identifier(), "txt": info.mdns_txt_records(file.identifier()).into_iter().collect::<std::collections::BTreeMap<_, _>>() },
        "authTags": tags,
        "tls": tls_psk::vectors(),
    })
}

/// Prints its port, takes one call, and prints the pairing that came of it.
async fn host() -> Value {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    println!("{}", listener.local_addr().unwrap().port());
    let mut info = PairableHostInfo::generate("Rust host", "Mac17,7");
    info.allows_pinless_pairing = true;
    let mut file = RpPairingFile::generate("Rust host");
    let mut host = PairableHost::new(RpPairingSocket::new_device(listener.accept().await.unwrap().0), info);
    match host.accept(&mut file, |_| async {}).await {
        Ok(peer) => json!({ "file": String::from_utf8(file.to_bytes()).unwrap(), "peer": peer.name, "key": hex(host.encryption_key()) }),
        Err(e) => json!({ "error": e.to_string() }),
    }
}

/// Verifies, opens the tunnel, sends `size` bytes through it and reads as many back.
async fn client(port: u16, path: &str) -> Result<Value, IdeviceError> {
    let mut file = RpPairingFile::from_bytes(&std::fs::read(path).unwrap())?;
    let mut client = RemotePairingClient::new(RpPairingSocket::new(TcpStream::connect(("127.0.0.1", port)).await?), "Unhand");
    client.attempt_pair_verify().await?;
    client.validate_pairing(&mut file).await?;
    let next = client.create_tcp_listener().await?;
    let tunnel = connect_tls_psk_tunnel_native(TcpStream::connect(("127.0.0.1", next)).await?, client.encryption_key()).await?;
    let info = tunnel.info.clone();
    let (mut reading, mut writing) = tokio::io::split(tunnel.into_inner());
    let sent: Vec<u8> = (0..100_000u32).map(|i| (i * 7) as u8).collect();
    let mut back = vec![0u8; sent.len()];
    let (wrote, read) = tokio::join!(async { writing.write_all(&sent).await?; writing.flush().await }, reading.read_exact(&mut back));
    (wrote?, read?);
    Ok(json!({ "client": info.client_address, "server": info.server_address, "mtu": info.mtu, "rsd": info.server_rsd_port, "same": back == sent }))
}

/// Pairs as `idevice` does with an Apple TV, but has the other side ask for no verification first.
async fn pair(port: u16) -> Result<Value, IdeviceError> {
    let mut socket = RpPairingSocket::new(TcpStream::connect(("127.0.0.1", port)).await?);
    socket.send_plain(plist!({ "request": { "_0": { "handshake": { "_0": { "hostOptions": { "attemptPairVerify": false }, "wireProtocolVersion": 26 } } } } }), 0).await?;
    socket.recv_plain().await?;
    let mut client = RemotePairingClient::new(socket, "Rust caller");
    client.pair(&mut RpPairingFile::generate("Rust caller"), || async { "000000".to_string() }).await?;
    Ok(json!({ "peer": client.paired_peer_device()?.name }))
}

#[tokio::main(flavor = "current_thread")]
async fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let port = args.get(1).and_then(|p| p.parse().ok()).unwrap_or(0);
    let failed = |e: IdeviceError| json!({ "error": e.to_string() });
    let answer = match args.first().map(String::as_str) {
        Some("vectors") => vectors().await,
        Some("host") => host().await,
        Some("client") => client(port, &args[2]).await.unwrap_or_else(failed),
        Some("pair") => pair(port).await.unwrap_or_else(failed),
        _ => panic!("vectors | host | client PORT FILE | pair PORT"),
    };
    println!("{answer}");
}
