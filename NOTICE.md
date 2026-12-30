# Notices

PhoneConnector's own code is under the [MIT License](LICENSE). It stands on the work of the projects below. What comes from
them stays under their licences and copyright. Where it was changed, the changes are ours.

## In the iPhone app

| Project | Licence | What it is here for |
|---|---|---|
| [idevice](https://github.com/jkcoxson/idevice), © 2026 Jackson Coxson | [MIT](ios/licenses/idevice-MIT.txt) | The library that talks to the iPhone's own control services. |
| [iphone-control](https://github.com/Derrors/iphone-control), © 2026 iphone-control contributors | [MIT](ios/core/vendor/ictl-ax/LICENSE) | Reads the screen. Its `ictl-ax` is copied into `ios/core/vendor/ictl-ax`. |
| [Mobile Dive](https://github.com/PallavAg/mobile-dive), © 2026 PallavAg | [Apache-2.0](ios/licenses/Apache-2.0.txt) | How to pair an iPhone with itself, and how to keep the app running while its owner is in Settings. |
| [cell-use](https://github.com/Raynan00/cell-use), © 2026 Raynan Wuyep and cell-use contributors | [Apache-2.0](ios/licenses/Apache-2.0.txt) | The VPN that leads the iPhone back to itself, and how to load Apple's developer image. |
| [Pinky](https://github.com/DIYgod/pinky), by DIYgod | [Apache-2.0](ios/licenses/Apache-2.0.txt) | The same two things. |
| [Freefall](https://github.com/senoldogann/freefall), © 2026 Senol Dogan | [MIT](ios/licenses/Freefall-MIT.txt) | How to keep the connection when the iPhone moves to mobile data. |

We came to cell-use through [PhoneDive](https://github.com/tamtom/phonedive), whose `ios/` folder carried it under Apache-2.0
at the time ([`015b699`](https://github.com/tamtom/phonedive/tree/015b69940508d4795733507e4c32a8c0403ae16b/ios), 28 December
2026). PhoneDive moved to GPL-3.0 on 30 December 2026, after this code was written.

The notice that comes with cell-use:

> cell-use
> Copyright 2026 Raynan Wuyep and cell-use contributors.
>
> Original project code is licensed under the Apache License, Version 2.0.
> Third-party components retain their own licenses and copyright notices.

Apple's developer image is not part of this repository. The iPhone app downloads it, and Apple's terms apply to it.

## In the relay

[MCP TypeScript SDK](https://github.com/modelcontextprotocol/typescript-sdk) and [Zod](https://github.com/colinhacks/zod), installed
from npm under their own licences.

## Names

iPhone, iOS, Siri and Safari are trademarks of Apple Inc. Android and Gemini are trademarks of Google LLC. ChatGPT is a trademark of
OpenAI, Claude of Anthropic. PhoneConnector is an independent project and is not affiliated with any of them.
