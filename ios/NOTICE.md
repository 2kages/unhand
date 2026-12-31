# Whose work is in `ios/`

The app's own code is under the [MIT licence](../LICENSE). These projects are in it or stood behind it. Their licences are in
[`licenses/`](licenses), which the app also shows in Settings › Licences. Files with adapted code say so at their top.

| Here | What | From | Licence |
|---|---|---|---|
| `core/vendor/ictl-ax/` | copied, then cut down | [iphone-control](https://github.com/Derrors/iphone-control) `crates/ictl-ax` at `b232ac9` | MIT |
| `core/src/screen.rs` (where the keyboard begins) | adapted | iphone-control `crates/ictl-ax/src/node.rs` | MIT |
| `core/src/pair.rs` | adapted | [Mobile Dive](https://github.com/PallavAg/mobile-dive) `iOS/Native/Pair.rs`; [Freefall](https://github.com/senoldogann/freefall) `mac/src/invitation.rs` | Apache-2.0; MIT |
| `core/src/apps.rs` (`load_apps`) | adapted | Mobile Dive `iOS/Native/Names.rs` | Apache-2.0 |
| `core/src/ddi.rs` | adapted | Freefall `mac/src/image.rs` | MIT |
| `core/src/lock.rs` | adapted | Freefall `mac/src/phone/lock.rs`; the way to the keypad follows iphone-control | MIT |
| `core/src/link.rs` (addresses, staying on after Wi-Fi) | adapted | Freefall `mac/src/alone.rs` | MIT |
| `App/Services/Pairing.swift` | adapted | Mobile Dive `iOS/App/SelfPair.swift` | Apache-2.0 |
| `App/Services/DeveloperImage.swift` | adapted | Mobile Dive `iOS/App/FlightAssets.swift` | Apache-2.0 |
| `Shared/Secrets.swift` (`load`, `save`) | adapted | Freefall `ios/App/Alone.swift` | MIT |
| `Tunnel/PacketTunnelProvider.swift` (the way back to the phone) | adapted | Freefall `ios/Route/RouteProvider.swift` | MIT |
| `App/Resources/Fonts/` | copied | [Geist](https://github.com/vercel/geist-font) 1.10.0 | OFL 1.1 |

The core is built on [idevice](https://github.com/jkcoxson/idevice) (MIT, Copyright 2026 Jackson Coxson), and on other libraries
that Cargo fetches. Their notices are in [`licenses/Rust-crates.txt`](licenses/Rust-crates.txt), written by
`scripts/rust-licences.py`.

Mobile Dive comes with a NOTICE. The parts of it that concern the adapted code are in
[`licenses/Mobile-Dive-NOTICE.txt`](licenses/Mobile-Dive-NOTICE.txt). The other sources of adapted code are under MIT or OFL.

Copyright of the above: iphone-control, 2026 iphone-control contributors. Mobile Dive, 2026 PallavAg. Freefall, 2026 Senol Dogan.
Geist, 2026 The Geist Project Authors.

The idea of a VPN that leads the phone back to itself is also that of [cell-use](https://github.com/Raynan00/cell-use) (Copyright
2026 Raynan Wuyep and cell-use contributors) and [Pinky](https://github.com/DIYgod/pinky) (by DIYgod), both Apache-2.0. We came to
cell-use through [PhoneDive](https://github.com/tamtom/phonedive).

Apple's developer image is not in here. The app downloads it from Apple's files as kept by
[DeveloperDiskImage](https://github.com/doronz88/DeveloperDiskImage), and Apple's terms apply to it.
