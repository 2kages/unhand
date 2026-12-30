//! Pairs the phone with itself, without a computer: the owner picks this app in Settings (iOS 27), and iOS calls in.
//!
//! Adapted from Mobile Dive, iOS/Native/Pair.rs, Copyright 2026 PallavAg, Apache-2.0, and Freefall,
//! mac/src/invitation.rs, Copyright (c) 2026 Senol Dogan, MIT. Changed: one request to offer and one to accept, other names, our own errors.
//! The licences are in ios/licenses.

use std::{collections::BTreeMap, net::IpAddr, time::Duration};

use idevice::remote_pairing::{PairableHost, PairableHostInfo, RpPairingFile, RpPairingSocket};
use tokio::{net::TcpListener, sync::Notify, time::timeout};

use crate::link::Result;

pub const STOPPED: &str = "stopped";

/// An offer to be paired with. The app announces it with Bonjour as `_remotepairing-pairable-host._tcp`.
pub struct Offer {
    file: RpPairingFile,
    info: PairableHostInfo,
    listener: std::net::TcpListener,
    pub stop: Notify,
}

impl Offer {
    /// `name`: what Settings shows.
    pub fn new(name: &str) -> std::io::Result<Self> {
        let mut info = PairableHostInfo::generate(name, "Mac17,7");
        // iOS asks the owner itself; a code to copy from one app into another adds nothing.
        info.allows_pinless_pairing = true;
        // Takes IPv4 calls as well.
        let listener = std::net::TcpListener::bind("[::]:0")?;
        listener.set_nonblocking(true)?;
        Ok(Self { file: RpPairingFile::generate(name), info, listener, stop: Notify::new() })
    }

    pub fn port(&self) -> std::io::Result<u16> {
        Ok(self.listener.local_addr()?.port())
    }

    /// The name to announce it with.
    pub fn service(&self) -> &str {
        self.file.identifier()
    }

    pub fn txt(&self) -> BTreeMap<String, String> {
        self.info.mdns_txt_records(self.service()).into_iter().collect()
    }

    /// Waits until the owner has agreed in Settings. The answer lets whoever has it into the phone.
    pub async fn accept(&self) -> Result<Vec<u8>> {
        tokio::select! {
            record = self.calls() => record,
            _ = self.stop.notified() => Err(STOPPED.into()),
        }
    }

    async fn calls(&self) -> Result<Vec<u8>> {
        let listener = TcpListener::from_std(self.listener.try_clone().map_err(|e| e.to_string())?).map_err(|e| e.to_string())?;
        loop {
            let Ok((stream, from)) = listener.accept().await else { continue };
            // Others on the Wi-Fi see the offer, too. It is for this phone only.
            let own: Vec<IpAddr> = if_addrs::get_if_addrs().map_err(|e| e.to_string())?.iter().map(|i| i.ip()).collect();
            if !own.contains(&from.ip().to_canonical()) {
                continue;
            }
            let mut file = self.file.clone();
            let mut host = PairableHost::new(RpPairingSocket::new_device(stream), self.info.clone());
            let paired = timeout(Duration::from_secs(75), host.accept(&mut file, |_| async {})).await;
            // Until then iOS may call and hang up again, or the owner say no at first.
            if let Ok(Ok(_)) = paired {
                return Ok(file.to_bytes());
            }
        }
    }
}
