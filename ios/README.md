# Unhand for iPhone

An app that lets ChatGPT, Claude or another AI read the screen and tap for you, on the iPhone it is installed on. No computer. It needs
iOS 27.

To use it, install it from TestFlight: <https://testflight.apple.com/join/jqrFyWqC>. The app leads you through the setup. This page
is for people who want to build or change it.

```
ChatGPT / Claude / another AI
   │  https://<relay>/mcp/<this phone's code and key>: whoever has this address can use the phone
relay (../relay)               passes commands on, stores no content
   │  a WebSocket that the iPhone opens, so it works on mobile data
Tunnel (the VPN in the app)    the Rust core runs here: iOS stops an app that is hidden, but not its VPN
   │  10.7.0.1: packets come back to the phone itself
Apple's control services       what Xcode uses too: read the screen, tap, type, open apps
```

## Build

You need a Mac with Xcode 26 or later, [Rust](https://rustup.rs) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
./build.sh                # an unsigned archive in build/, to see whether it builds
./test.sh                 # the core's tests; ./test.sh "iPhone 17" also runs the app's in that simulator
```

To put it on your own phone you need a **paid** Apple developer account, because the app has a VPN.

1. Create `Config.local.xcconfig` with your own values. [`Config.xcconfig`](Config.xcconfig) explains them. Git ignores your file.
2. On developer.apple.com create two app IDs, `APP_ID` and `APP_ID.tunnel`, both with Network Extensions and App Groups.
   With `-allowProvisioningUpdates` Xcode can do that for you.
3. `./build.sh CODE_SIGNING_ALLOWED=YES -allowProvisioningUpdates`, then distribute the archive with Xcode's Organizer. Or run
   `xcodegen generate` and run the app from Xcode.

After a change of the core's dependencies run `python3 scripts/rust-licences.py`: it checks their licences and writes
`licenses/Rust-crates.txt`, which the app shows.

To use your own relay, deploy [`../relay`](../relay) and set `RELAY_HOST`.

## Where things are

| Folder | What |
|---|---|
| `App/Model` | `AppModel`: what the screens show and what their buttons do. `Condition`: the state of each part, in words. `Setup`: the steps of onboarding |
| `App/Services` | the VPN, pairing, Apple's developer image, history, the call to the phone's own address |
| `App/Features` | the screens, a folder for each |
| `App/DesignSystem` | text styles, buttons, cards, and the line with its nodes. The design is in [`../design/DESIGN.md`](../design/DESIGN.md) |
| `App/Resources` | strings, colours and fonts. `scripts/sync-design.py` writes them from `../design`: change them there |
| `App/Demo` | every screen in every state without a phone behind it (debug builds only) |
| `Shared` | what the app and its tunnel both need: the secrets, the bridge to the core |
| `Tunnel` | the VPN: the core runs inside |
| `core` | the Rust core. `relay.rs` talks to the relay, `tools.rs` does what an AI asks, `phone.rs` and `link.rs` reach the phone |

What the relay and the phone say to each other is in [`../docs/protocol.md`](../docs/protocol.md). The tools an AI sees are in
`../relay/src/tools.js`.

**See a screen without a phone:** run the app in the simulator with `-demo ctl-ready`. The names are in
[`App/Demo/Demo.swift`](App/Demo/Demo.swift), for example `ob-pair-waiting`, `ctl-mcp-off` or `step-failed`. Add
`-AppleLanguages "(vi)"` for Vietnamese.

**Try the core on a Mac:** `cd core && PHONE_UDID=<your phone> cargo run --features usb --bin phonectl`, with the phone on a cable.
Without `PHONE_UDID` it touches no phone.

## Behaviour that must stay

- **Two switches.** *Allow control* off stops the VPN: nothing can be read or tapped. *MCP on* off only keeps AIs from calling in; the
  control stays open, so switching it on again works at once, also on mobile data. Either way ChatGPT keeps its link to the address,
  because the relay answers for the phone.
- **Closing the app closes everything.** Don't turn on VPN On Demand: iOS would start the tunnel again right after it ends.
- **History stays on the phone.**

## Why some code looks odd

Each of these was found on a real iPhone.

- **The tunnel watches the app's process** (`follow` in `PacketTunnelProvider.swift`). iOS ends a sleeping app without telling it, so the
  app can't switch anything off when it is closed. If iOS ended it for its memory, the tunnel goes on, and ends after 15 minutes
  without a command.
- **The screen reader is opened only for a command, and always told to stop** (`unread` in `core/src/phone.rs`). If it is left without a word,
  iOS's `axauditd` reads the whole screen again after every change, even with nobody connected, and the phone gets warm. The VPN
  itself takes 0.03 % of the processor.
- **iOS opens its control services only on Wi-Fi or in Airplane Mode.** Once open, they stay open on mobile data. iOS also ties a tunnel to
  the network of the moment, so when Wi-Fi comes back the app may start the tunnel once more (`lookNow` in `AppModel.swift`).
  Airplane Mode can't finish a first setup: Apple's developer image has to be downloaded and signed. So the setup asks for Wi-Fi alone
  (`onMobile` in `Condition.swift`).
- **ChatGPT Voice is greeted by typing** (`greet` in `core/src/tools.rs`). The link that opens Voice drops any text in it, and pasting makes iOS
  ask first, which takes 5 to 8 seconds. What is typed before the keyboard shows is lost. The link ends a voice chat that is already
  on, so after 4 seconds the core taps "Switch to Voice". The core does all this because iOS stops the app as soon as the Siri command is done.
- **The app list asks for a few fields only** (`load_apps` in `core/src/apps.rs`). With all fields the answer alone would use up the memory that iOS gives an
  extension.
- **Never write "iPhone" in the description of the Siri command.** Apple refuses the app for it (error 90626).
- **Pairing keeps the app awake with a continued processing task.** iOS stops an app 30 seconds after it leaves the screen, too soon to
  find the page in Settings.
- **The page is called Developer Mode in the language of the phone,** which may differ from the app's (`developerModePage`).

Two things that were not found that way:

- **A failure is not shown at once** (`patience` in `Services.swift`). The core, the VPN, Apple's developer image, the relay and the test get
  another try for 25 seconds, as the first start fails at times where the second works. Why each try failed is kept on the phone: hold the
  version in Settings to copy it.
- **A new app begins in Vietnamese only on a phone that speaks it and is in Vietnam** (`begin` in `Language.swift`). Only such a phone asks
  the relay's host for the country of its address, once, and sends neither its
  language nor a version with it.

## Limits

- iOS 27, for pairing without a computer. An unlocked phone, or its passcode saved in Settings. One VPN at a time.
- After a restart, open the app once. There is no need to pair again.
- Out on mobile data, don't swipe the app closed. If you did, open it, turn on Airplane Mode until it says that control is open, then turn it off.
- It uses services that Apple made for developers, and Apple takes VPN apps only from organisations: the App Store is unlikely to accept
  it. TestFlight does.
- From April 2027 Apple takes only apps built with Xcode 27 or later.

Whose work this builds on: [NOTICE.md](NOTICE.md).
