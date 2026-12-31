//! Opening apps by the name on their icon, and links.
//!
//! Which apps count, and the few fields asked for (`load_apps`), are adapted from Mobile Dive, iOS/Native/Names.rs,
//! Copyright 2026 PallavAg, Apache-2.0 (ios/licenses/Apache-2.0.txt). Changed: the folder of the app is kept too.

use std::time::Duration;

use idevice::{core_device::CoreDeviceServiceClient, installation_proxy::InstallationProxyClient, xpc};
use plist::Value;
use tokio::time::sleep;
use unicode_normalization::UnicodeNormalization;
use uuid::Uuid;

use crate::{
    link::{self, Result, Stream},
    phone::{NO_IMAGE, Phone},
};

const SERVICE: &str = "com.apple.coredevice.appservice";
const SAFARI: &str = "com.apple.mobilesafari";

#[derive(Clone, Debug)]
pub struct App {
    pub name: String,
    pub id: String,
    /// The part of its path that no other app has.
    folder: String,
}

/// Without case, accents and signs, so that "may anh" finds "Máy ảnh".
fn plain(s: &str) -> String {
    s.nfd().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).map(|c| if c == 'đ' { 'd' } else { c }).collect()
}

/// The one app meant by `name`, or the names to choose from.
fn choose<'a>(apps: &'a [App], name: &str) -> std::result::Result<&'a App, Vec<&'a str>> {
    let wanted = plain(name);
    if wanted.is_empty() {
        return Err(Vec::new());
    }
    let matching = |test: &dyn Fn(&str) -> bool| apps.iter().filter(|a| test(&plain(&a.name))).collect::<Vec<_>>();
    for found in [matching(&|n| n == wanted), matching(&|n| n.starts_with(&wanted)), matching(&|n| n.contains(&wanted))] {
        match found[..] {
            [] => {}
            [one] => return Ok(one),
            _ => return Err(found.iter().map(|a| a.name.as_str()).collect()),
        }
    }
    apps.iter().find(|a| a.id.eq_ignore_ascii_case(name)).ok_or_else(Vec::new)
}

impl Phone {
    /// Only these few fields: with all of them the answer alone would use up the memory iOS gives the extension.
    pub async fn load_apps(&mut self) -> Result<()> {
        let fields = ["CFBundleIdentifier", "CFBundleDisplayName", "CFBundleName", "ApplicationType", "SBAppTags", "IsAppClip", "Path"];
        let mut wanted = plist::Dictionary::new();
        wanted.insert("ApplicationType".into(), "Any".into());
        wanted.insert("ReturnAttributes".into(), Value::Array(fields.map(Value::from).to_vec()));
        let mut list: InstallationProxyClient = self.service().await?;
        let all = link::within("apps", 8, list.browse(Some(Value::Dictionary(wanted)))).await?;
        self.apps = all
            .iter()
            .filter_map(|app| {
                let app = app.as_dictionary()?;
                let text = |key: &str| app.get(key).and_then(Value::as_string).filter(|s| !s.is_empty());
                let hidden = app.get("SBAppTags").and_then(Value::as_array).is_some_and(|t| t.iter().any(|t| t.as_string() == Some("hidden")));
                let clip = app.get("IsAppClip").and_then(Value::as_boolean) == Some(true);
                if hidden || clip || !matches!(text("ApplicationType"), Some("System" | "User")) {
                    return None;
                }
                // …/Application/<number>/Name.app for most, /Applications/Name.app for those that belong to iOS.
                let mut path = text("Path")?.rsplit('/');
                let own = path.next()?;
                let folder = path.next().filter(|above| above.contains('-')).unwrap_or(own);
                let name = text("CFBundleDisplayName").or_else(|| text("CFBundleName"))?;
                Some(App { name: name.into(), id: text("CFBundleIdentifier")?.into(), folder: folder.into() })
            })
            .collect();
        self.apps.sort_unstable_by(|a, b| a.name.cmp(&b.name));
        Ok(())
    }

    /// Those of `ids` that are in the list.
    pub fn installed(&self, mut ids: Vec<String>) -> Vec<String> {
        ids.retain(|id| self.apps.iter().any(|a| a.id == *id));
        ids
    }

    pub fn app_names(&self) -> Vec<&str> {
        self.apps.iter().map(|a| a.name.as_str()).collect()
    }

    async fn app(&mut self, name: &str) -> Result<App> {
        // A name that isn't known may belong to an app installed since the list was read.
        if choose(&self.apps, name).is_err() {
            self.load_apps().await?;
        }
        match choose(&self.apps, name) {
            Ok(app) => Ok(app.clone()),
            Err(similar) if similar.is_empty() => Err(format!("There is no app named \"{name}\". Apps on this iPhone: {}", self.app_names().join(", "))),
            Err(similar) => Err(format!("Several apps match \"{name}\": {}. Call again with the exact name.", similar.join(", "))),
        }
    }

    /// The process of an app, while it runs.
    async fn process(&mut self, app: &App) -> Result<Option<i64>> {
        let folder = format!("/{}/", app.folder);
        Ok(self.processes().await?.into_iter().find(|(_, file)| file.contains(&folder) && !file.contains(".appex/")).map(|(pid, _)| pid))
    }

    /// Ends an app. The answer: whether it was running.
    pub async fn close(&mut self, name: &str) -> Result<bool> {
        let app = self.app(name).await?;
        if std::env::current_exe().is_ok_and(|own| own.to_string_lossy().contains(&format!("/{}/", app.folder))) {
            return Err("Closing this app would end your control of the iPhone. If the user wants that, ask them to swipe it closed themselves.".into());
        }
        let Some(pid) = self.process(&app).await? else { return Ok(false) };
        self.end(pid).await?;
        Ok(true)
    }

    /// Brings an app to the front, with a link for it if given. A link alone goes to Safari.
    pub async fn open(&mut self, app: Option<&str>, url: Option<&str>) -> Result<()> {
        let app = self.app(app.unwrap_or(SAFARI)).await?;
        let nothing = || xpc::XPCObject::Dictionary(xpc::Dictionary::new());
        let request = xpc!({
            "applicationSpecifier": { "bundleIdentifier": { "_0": app.id.as_str() } },
            "options": {
                "arguments": Vec::<&str>::new(),
                "environmentVariables": nothing(),
                "standardIOUsesPseudoterminals": true,
                "startStopped": false,
                "terminateExisting": false,
                "user": { "active": true },
                "platformSpecificOptions": &b"<plist version=\"1.0\"><dict/></plist>"[..],
                "payloadURL":? url.map(|url| xpc!({ "relative": url })),
                // Which version of the app is meant, from the phone's register of apps. Without it the phone takes the
                // present one, and waits 10 s where the Home Screen knows the app by an older one. This names none.
                "installationResult": {
                    "applicationBundleId": app.id.as_str(),
                    "installationURL": { "relative": "file:///" },
                    "databaseUUID": Uuid::nil(),
                    "databaseSequenceNumber": 0u64,
                    "_persistentIdentifier": Vec::<u8>::new(),
                },
            },
            "standardIOIdentifiers": nothing(),
        });
        let link = self.link().await?;
        let port = link.rsd.services.get(SERVICE).ok_or(NO_IMAGE)?.port;
        let stream: Stream = Box::new(link::within("apps", 4, link.handle.connect(port)).await?);
        let mut service = link::within("apps", 4, CoreDeviceServiceClient::new(stream)).await?;
        let answer = link::within("open", 15, service.invoke("com.apple.coredevice.feature.launchapplication", request.to_dictionary())).await?;
        let pid = answer.as_dictionary().and_then(|a| a.get("processToken")?.as_dictionary()?.get("processIdentifier")?.as_signed_integer());
        // The answer comes before the app is on the screen.
        let ax = self.ax().await?;
        for _ in 0..25 {
            if ax.frontmost_app_within(Duration::from_secs(2)).await.is_ok_and(|front| Some(front.pid) == pid) {
                break;
            }
            sleep(Duration::from_millis(200)).await;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn knows_which_apps_are_there() {
        let mut phone = Phone::new(link::Route::Loopback { pairing: Vec::new(), port: 0 });
        phone.apps = vec![App { name: "Claude".into(), id: "com.anthropic.claude".into(), folder: String::new() }];
        assert_eq!(phone.installed(vec!["com.openai.chat".into(), "com.anthropic.claude".into()]), ["com.anthropic.claude"]);
    }

    #[test]
    fn finds_an_app_by_its_name() {
        let apps: Vec<_> = ["Máy ảnh", "Ảnh", "Google", "Google Maps", "Điện thoại"].map(|n| App { name: n.into(), id: format!("id.{}", plain(n)), folder: String::new() }).to_vec();
        assert_eq!(choose(&apps, "may anh").unwrap().name, "Máy ảnh");
        assert_eq!(choose(&apps, "google").unwrap().name, "Google");
        assert_eq!(choose(&apps, "maps").unwrap().name, "Google Maps");
        assert_eq!(choose(&apps, "dien thoai").unwrap().name, "Điện thoại");
        assert_eq!(choose(&apps, "goo").unwrap_err(), ["Google", "Google Maps"]);
        assert!(choose(&apps, "Zalo").unwrap_err().is_empty());
        assert_eq!(choose(&apps, "id.google").unwrap().name, "Google");
    }
}
