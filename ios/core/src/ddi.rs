//! Apple's developer image, which brings the services that read and operate the phone. iOS keeps it, also over a restart.
//! Apple signs it for each phone and each time: `request` is what to send to Apple, `install` takes the answer.
//!
//! What the request to Apple says, and waiting for the services after the install, are adapted from Freefall, mac/src/image.rs,
//! Copyright (c) 2026 Senol Dogan, MIT (ios/licenses/Freefall-MIT.txt).

use std::path::Path;

use idevice::{cryptexd::{self, Cryptex1Assets, CryptexInstallRequest, CryptexdClient}, tss::TSSRequest};
use plist::{Dictionary, Value};

use crate::{link::{Result, Stream, within}, phone::{NO_IMAGE, Phone}};

/// iOS lists the image, but its services are not there.
pub const STUCK: &str = "restart-needed";

type Client = CryptexdClient<Stream>;

/// What Apple needs to know. None: the phone has everything already. `folder`: `BuildManifest.plist` and the four files
/// it names.
pub async fn request(phone: &mut Phone, folder: &Path) -> Result<Option<Vec<u8>>> {
    match phone.check().await {
        Ok(()) => return Ok(None),
        Err(why) if why != NO_IMAGE => return Err(why),
        Err(_) => {}
    }
    let assets = within("files", 10, Cryptex1Assets::load(folder)).await?;
    let link = phone.link().await?;
    if within("image", 5, cryptexd::installed_ddi(&mut link.handle, &mut link.rsd)).await?.is_some() {
        return Err(STUCK.into());
    }
    let chip = within("chip", 5, phone.service::<Client>().await?.read_personalization_identifiers()).await?;
    let domain = assets.nonce_domain().map_err(|e| e.to_string())?;
    let nonce = within("nonce", 5, phone.service::<Client>().await?.cryptex_nonce(domain)).await?;
    let mut tags = TSSRequest::new();
    tags.add_cryptex1_tags(&assets.build_identity, &chip, &nonce).map_err(|e| e.to_string())?;
    // The library would send it unencrypted, and it holds the number of the phone's chip.
    let parts = assets.build_identity.get("Manifest").and_then(Value::as_dictionary).ok_or("manifest")?;
    let own = ["@HostPlatformInfo", "@VersionInfo", "@UUID", "@Cryptex1,Ticket", "Cryptex1,Nonce", "Cryptex1,ProductionMode", "Cryptex1,UDID"];
    let keys = own.into_iter().chain(assets.build_identity.keys().map(String::as_str)).chain(parts.keys().map(String::as_str));
    let body: Dictionary = keys.filter_map(|key| Some((key.to_string(), tags.remove(key)?))).collect();
    let mut xml = Vec::new();
    Value::Dictionary(body).to_writer_xml(&mut xml).map_err(|e| e.to_string())?;
    Ok(Some(xml))
}

pub async fn install(phone: &mut Phone, folder: &Path, answer: &[u8]) -> Result<()> {
    let ticket = ticket(answer)?;
    let assets = within("files", 10, Cryptex1Assets::load(folder)).await?;
    let properties = assets.cryptex1_properties().map_err(|e| e.to_string())?;
    let order = CryptexInstallRequest::new(assets.image, assets.trustcache, ticket, assets.info, assets.volumehash, properties);
    within("install", 90, phone.service::<Client>().await?.install(order)).await?;
    // Its services come up a moment later.
    for _ in 0..10 {
        tokio::time::sleep(std::time::Duration::from_millis(500)).await;
        if phone.check().await.is_ok() {
            return Ok(());
        }
    }
    Err(STUCK.into())
}

/// `STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING=<plist>`, or another status and why.
fn ticket(answer: &[u8]) -> Result<Vec<u8>> {
    let text = String::from_utf8_lossy(answer);
    let (status, list) = text.split_once("&REQUEST_STRING=").ok_or_else(|| format!("Apple: {}", text.chars().take(120).collect::<String>()))?;
    let list: Dictionary = plist::from_bytes(list.trim().as_bytes()).map_err(|_| format!("Apple: {status}"))?;
    let ticket = list.get("Cryptex1,Ticket").or_else(|| list.get("ApImg4Ticket")).and_then(Value::as_data);
    Ok(ticket.ok_or_else(|| format!("Apple: {status}"))?.to_vec())
}

#[cfg(test)]
mod tests {
    #[test]
    fn reads_the_answer_of_apple() {
        let list = r#"<?xml version="1.0"?><plist version="1.0"><dict><key>Cryptex1,Ticket</key><data>AQID</data></dict></plist>"#;
        assert_eq!(super::ticket(format!("STATUS=0&MESSAGE=SUCCESS&REQUEST_STRING={list}\n").as_bytes()).unwrap(), [1, 2, 3]);
        assert_eq!(super::ticket(b"STATUS=94&MESSAGE=This device isn't eligible.").unwrap_err(), "Apple: STATUS=94&MESSAGE=This device isn't eligible.");
    }
}
