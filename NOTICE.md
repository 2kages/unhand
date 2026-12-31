# Notices

Unhand's own code is under the [MIT License](LICENSE). The code and fonts below come from others and stay under their
licences and copyright. Which file holds what: [`ios/NOTICE.md`](ios/NOTICE.md).

## In the iPhone app

| Project | Licence | What is in here |
|---|---|---|
| [idevice](https://github.com/jkcoxson/idevice), Copyright 2026 Jackson Coxson | [MIT](ios/licenses/idevice-MIT.txt) | Used as a library: it talks to the iPhone's own control services. |
| [iphone-control](https://github.com/Derrors/iphone-control), Copyright 2026 iphone-control contributors | [MIT](ios/licenses/iphone-control-MIT.txt) | Its `ictl-ax`, which reads the screen, copied and cut down. Adapted: finding where the keyboard begins. |
| [Mobile Dive](https://github.com/PallavAg/mobile-dive), Copyright 2026 PallavAg | [Apache-2.0](ios/licenses/Apache-2.0.txt) | Adapted: pairing the iPhone with itself, the list of apps, the download of Apple's developer image. |
| [Freefall](https://github.com/senoldogann/freefall), Copyright 2026 Senol Dogan | [MIT](ios/licenses/Freefall-MIT.txt) | Adapted: pairing, installing the developer image, the tunnel back to the phone, staying connected after Wi-Fi, keeping the secrets. |

From the notice that comes with Mobile Dive ([all of it](https://github.com/PallavAg/mobile-dive/blob/HEAD/NOTICE)):

> Mobile Dive
> Copyright 2026 PallavAg
>
> Original Mobile Dive code is licensed under the Apache License, Version 2.0, in LICENSE.

The idea of a VPN that leads the phone back to itself is also that of [cell-use](https://github.com/Raynan00/cell-use) and
[Pinky](https://github.com/DIYgod/pinky). We came to cell-use through [PhoneDive](https://github.com/tamtom/phonedive). We compared
our files with PhoneDive's and found no substantive match.

Apple's developer image is not part of this repository. The iPhone app downloads it, and Apple's terms apply to it.

## Fonts

[Geist and Geist Mono](https://github.com/vercel/geist-font), Copyright 2026 The Geist Project Authors, under the
[SIL Open Font License 1.1](ios/licenses/Geist-OFL.txt). They are in both apps, the website and the design mockups.

[Fraunces](https://github.com/undercasetype/Fraunces), Copyright 2018 The Fraunces Project Authors, and
[Nunito](https://github.com/googlefonts/nunito), Copyright 2014 The Nunito Project Authors, under the
[same licence](site/fonts/OFL.txt). They are on the website.

## Icons

[Material Symbols](https://github.com/google/material-design-icons), Copyright Google LLC, under the
[Apache License 2.0](ios/licenses/Apache-2.0.txt). They are in the Android app and the design mockups.

## In the relay

[MCP TypeScript SDK](https://github.com/modelcontextprotocol/typescript-sdk) and [Zod](https://github.com/colinhacks/zod), installed
from npm under their own licences.

## Names

iPhone, iOS, Siri and Safari are trademarks of Apple Inc. Android and Gemini are trademarks of Google LLC. ChatGPT is a trademark of
OpenAI, Claude of Anthropic. Unhand is an independent project and is not affiliated with any of them.
