//! The way to the phone's own control services: over the phone's loopback (inside the app) or the cable (Mac tests).
//!
//! The address pair 10.7.0.1 / 10.7.0.2, and keeping the link when the phone moves to mobile data, are adapted from Freefall,
//! mac/src/alone.rs, Copyright (c) 2026 Senol Dogan, MIT (ios/licenses/Freefall-MIT.txt).

use std::{net::{IpAddr, Ipv4Addr}, num::NonZeroU32, os::fd::AsRawFd, time::Duration};

use idevice::{
    IdeviceError, ReadWrite,
    remote_pairing::{RemotePairingClient, RpPairingFile, RpPairingSocket, connect_tls_psk_tunnel_native, errors::RemotePairingError},
    rsd::RsdHandshake,
    tcp::{adapter::Adapter, handle::AdapterHandle},
};
use tokio::{
    net::{TcpSocket, TcpStream},
    task::JoinSet,
    time::timeout,
};

pub type Stream = Box<dyn ReadWrite>;
pub type Result<T> = std::result::Result<T, String>;

/// The app's packet tunnel sends back what goes to `PEER`, as if it came from there. `OWN` is the phone's end of it.
const PEER: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 1);
const OWN: Ipv4Addr = Ipv4Addr::new(10, 7, 0, 2);
const LABEL: &str = "PhoneConnector";
/// iOS hands out ports in order from here, so a service started at boot sits near the start.
const FIRST_PORT: u16 = 49152;

pub const NOT_PAIRED: &str = "pairing-rejected";
pub const NO_SERVICE: &str = "pairing-service-not-found";
/// iOS lets nobody in who comes over mobile data, but leaves alone who came in before.
pub const ON_MOBILE: &str = "mobile-data";
pub const NO_TUNNEL: &str = "tunnel-off";

#[derive(Clone)]
pub enum Route {
    /// `pairing`: the record made by [`crate::pair`]. `port`: where the pairing service was last found (0: not known).
    Loopback { pairing: Vec<u8>, port: u16 },
    #[cfg(feature = "usb")]
    Usb,
}

pub struct Link {
    pub handle: AdapterHandle,
    pub rsd: RsdHandshake,
    /// Where the list of services is had, which also tells whether the connection still works.
    pub entry: u16,
    /// The pairing service's port, to try first next time.
    pub port: u16,
}

/// `search`: how long to look for the pairing service if it is not where it was.
pub async fn connect(route: &Route, search: Duration) -> Result<Link> {
    // Boxed: opening a connection needs much room, and everything that waits for it would need as much on the stack.
    match route {
        Route::Loopback { pairing, port } => Box::pin(loopback(pairing, *port, search)).await,
        #[cfg(feature = "usb")]
        Route::Usb => Box::pin(usb()).await,
    }
}

pub async fn within<T, E: std::fmt::Debug>(what: &str, seconds: u64, work: impl Future<Output = std::result::Result<T, E>>) -> Result<T> {
    match timeout(Duration::from_secs(seconds), work).await {
        Ok(done) => done.map_err(|e| format!("{what}: {e:?}")),
        Err(_) => Err(format!("{what}: timed out")),
    }
}

/// The tunnel's interface. What the extension itself sends goes past its tunnel unless bound to it.
fn tunnel() -> Result<NonZeroU32> {
    let all = if_addrs::get_if_addrs().map_err(|e| e.to_string())?;
    let own = all.iter().find(|i| i.ip() == IpAddr::V4(OWN)).ok_or(NO_TUNNEL)?;
    if is_mobile(&own.name) {
        return Err(ON_MOBILE.into());
    }
    own.index.and_then(NonZeroU32::new).ok_or_else(|| NO_TUNNEL.into())
}

/// Whether an interface counts as mobile data. A tunnel counts as the network it is tied to.
fn is_mobile(name: &str) -> bool {
    const MOBILE: u32 = 5; // IFRTYPE_FUNCTIONAL_CELLULAR in Apple's <net/if.h>
    kind(name) == Some(MOBILE)
}

/// What an interface counts as.
fn kind(name: &str) -> Option<u32> {
    /// `struct ifreq`
    #[repr(C)]
    struct Request {
        name: [u8; 16],
        kind: u32,
        rest: [u8; 12],
    }
    const SIOCGIFFUNCTIONALTYPE: libc::c_ulong = 0xC020_69AD;
    let mut request = Request { name: [0; 16], kind: 0, rest: [0; 12] };
    request.name.iter_mut().zip(name.bytes().take(15)).for_each(|(to, from)| *to = from);
    let socket = socket2::Socket::new(socket2::Domain::IPV4, socket2::Type::DGRAM, None).ok()?;
    let done = unsafe { libc::ioctl(socket.as_raw_fd(), SIOCGIFFUNCTIONALTYPE, &mut request) };
    (done == 0).then_some(request.kind)
}

async fn dial(port: u16, interface: NonZeroU32) -> std::io::Result<TcpStream> {
    let socket = socket2::Socket::new(socket2::Domain::IPV4, socket2::Type::STREAM, None)?;
    socket.set_nonblocking(true)?;
    socket.bind_device_by_index_v4(Some(interface))?;
    TcpSocket::from_std_stream(socket.into()).connect((PEER, port).into()).await
}

type Client = RemotePairingClient<RpPairingSocket<TcpStream>>;

/// Only the pairing service answers this; another listener on the port refuses it or stays silent.
async fn knock(port: u16, interface: NonZeroU32, patience: Duration) -> Option<Client> {
    let stream = timeout(patience, dial(port, interface)).await.ok()?.ok()?;
    let mut client = RemotePairingClient::new(RpPairingSocket::new(stream), LABEL);
    timeout(patience, client.attempt_pair_verify()).await.ok()?.ok()?;
    Some(client)
}

/// The pairing service: where it was last time, or else the first port from [`FIRST_PORT`] that answers as it.
async fn find(port: u16, interface: NonZeroU32, search: Duration) -> Result<(u16, Client)> {
    if port != 0 {
        if let Some(client) = knock(port, interface, Duration::from_secs(3)).await {
            return Ok((port, client));
        }
    }
    let mut ports = FIRST_PORT..=u16::MAX;
    let mut knocks = JoinSet::new();
    let ended = tokio::time::Instant::now() + search;
    loop {
        while knocks.len() < 32 {
            let Some(port) = ports.next() else { break };
            knocks.spawn(async move { (port, knock(port, interface, Duration::from_millis(700)).await) });
        }
        match tokio::time::timeout_at(ended, knocks.join_next()).await {
            Ok(Some(Ok((port, Some(client))))) => return Ok((port, client)),
            Ok(Some(_)) => {}
            _ => return Err(NO_SERVICE.into()),
        }
    }
}

async fn loopback(file: &[u8], port: u16, search: Duration) -> Result<Link> {
    let mut pairing = RpPairingFile::from_bytes(file).map_err(|_| NOT_PAIRED)?;
    let interface = tunnel()?;
    let (port, mut client) = find(port, interface, search).await?;
    // Verify only: a pairing the phone no longer knows must fail here, not start a new one. Other failures pass by themselves.
    let verify = async {
        match client.validate_pairing(&mut pairing).await {
            Err(IdeviceError::RemotePairing(RemotePairingError::PairVerifyFailed)) => Ok(false),
            other => other.map(|()| true),
        }
    };
    if !within("verify", 6, verify).await? {
        return Err(NOT_PAIRED.into());
    }
    let next = within("listener", 5, client.create_tcp_listener()).await?;
    let stream = within("tunnel port", 3, dial(next, interface)).await?;
    let tunnel = within("tunnel", 6, connect_tls_psk_tunnel_native(stream, client.encryption_key())).await?;
    let info = tunnel.info.clone();
    let address = |a: &str| a.parse().map_err(|_| "tunnel address".to_string());
    let mut adapter = Adapter::new(Box::new(tunnel.into_inner()), address(&info.client_address)?, address(&info.server_address)?);
    adapter.set_mss((info.mtu as usize).saturating_sub(60));
    services(adapter, info.server_rsd_port, port).await
}

async fn services(adapter: Adapter, entry: u16, port: u16) -> Result<Link> {
    let mut handle = adapter.to_async_handle();
    let stream = within("services", 5, handle.connect(entry)).await?;
    let rsd = within("services", 6, RsdHandshake::new(stream)).await?;
    Ok(Link { handle, rsd, entry, port })
}

/// The phone with this UDID (`PHONE_UDID`), on the cable or on this Mac's Wi-Fi, through the trust this Mac already has
/// with it. Never another one: other people's devices may be plugged in.
#[cfg(feature = "usb")]
async fn usb() -> Result<Link> {
    use idevice::{IdeviceService, core_device_proxy::CoreDeviceProxy, usbmuxd::{Connection, UsbmuxdAddr, UsbmuxdConnection}};
    let udid = std::env::var("PHONE_UDID").map_err(|_| "set PHONE_UDID")?;
    let mut mux = within("usbmuxd", 5, UsbmuxdConnection::default()).await?;
    let mut phones = within("usbmuxd", 5, mux.get_devices()).await?;
    phones.retain(|d| d.udid == udid);
    phones.sort_by_key(|d| !matches!(d.connection_type, Connection::Usb));
    let phone = phones.first().ok_or("this phone is neither on the cable nor on the Wi-Fi")?;
    let provider = phone.to_provider(UsbmuxdAddr::default(), LABEL);
    let proxy = within("CoreDeviceProxy", 8, CoreDeviceProxy::connect(&provider)).await?;
    let port = proxy.tunnel_info().server_rsd_port;
    services(proxy.create_software_tunnel().map_err(|e| format!("tunnel: {e:?}"))?, port, 0).await
}

#[cfg(test)]
mod tests {
    #[test]
    fn asks_what_an_interface_counts_as() {
        assert_eq!(super::kind("lo0"), Some(1)); // IFRTYPE_FUNCTIONAL_LOOPBACK
        assert_eq!(super::kind("nothing0"), None);
    }
}
