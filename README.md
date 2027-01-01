# Unhand

Let an AI you already use, such as ChatGPT, read your phone's screen and operate it for you, over
[MCP](https://modelcontextprotocol.io).

- **It works on the phone itself.** No computer has to stay connected, no jailbreak, no root.
- **You bring the AI.** You need no account with us for that: Unhand gives your AI an MCP address with ten tools. The iPhone app also shows an AI of its
  own, which isn't open yet; [what it does with data](SECURITY.md#who-sees-what).
- **The address is the key.** Whoever has it can use your phone while Unhand is switched on, and the phone doesn't ask. A new address in the app
  shuts every AI out.
- **Works with** ChatGPT, proven on a real iPhone, and with Claude Code, Codex CLI and Antigravity CLI, proven with a pretended phone. The Claude
  app takes such an address too, by its documentation; we have not tried it that way. Any other AI that can use an MCP server without a sign-in may work.
  Details and steps: [`docs/clients.md`](docs/clients.md).
- **It is yours to read and run**: both apps, and the relay between the phone and the AI, which you can host yourself.

| Part | State |
|---|---|
| [`ios/`](ios/README.md): iPhone app, iOS 27 | works, in beta |
| [`android/`](android/README.md): Android app, Android 11 or newer | tested on an emulator (Android 15), not yet on a real phone |
| [`relay/`](relay/README.md): the relay, a Cloudflare Worker | works |

## How it works

```
Your AI, such as ChatGPT or Claude Code
   │   MCP over HTTPS; the key is in the address
   ▼
relay   (relay/, Cloudflare Worker)     passes commands on, stores none of them
   ▲
   │   WebSocket, opened by the phone, so it works on Wi-Fi and on mobile data
Unhand on your phone
   │
   ├─ iPhone    a VPN that leads only back to the phone itself, where Apple's own developer services
   │            (the ones Xcode uses) read the screen, touch, type and open apps
   └─ Android   an accessibility service
```

The AI asks for the screen as text: every visible button, field and label with a number. Then it says "tap 12", and gets the
new screen back. When text is not enough, it takes a screenshot. The protocol is described in
[`docs/protocol.md`](docs/protocol.md).

## What the AI can do

| Tool | |
|---|---|
| `phone_read`, `phone_screenshot` | read the text and buttons on the screen; take a picture |
| `phone_wait` | wait for a text to appear or go away, or for the screen to change (up to 40 seconds) |
| `phone_apps`, `phone_open`, `phone_close` | list the apps, open an app or a web page, close an app |
| `phone_touch` | tap, double tap, hold, swipe, drag, scroll, zoom |
| `phone_button` | back, home, open apps, notifications, Control Centre / Quick Settings, volume, lock |
| `phone_type` | type into a field, and press Enter; not into password fields |
| `phone_clipboard` | read or set the clipboard |

The AI is told to read out the content and the amount and wait for your yes before it orders, pays, sends, posts or deletes, and
never to enter passwords or codes. That is an instruction to the AI, not a lock: see [Security](#security).

## What you need, and what it can't do

**iPhone**
- iOS 27. Pairing happens once, in Settings › Developer Mode, over Wi-Fi.
- The phone has to be **unlocked** while the AI uses it, or you save its passcode in the app, which then unlocks it for the AI.
  Off by default, for passcodes of digits only, and not right after a restart. [What that means](SECURITY.md#what-protects-your-phone).
- It runs as a VPN, and iOS allows only one VPN at a time. Only traffic from the phone to itself goes through it.
- Be on **Wi-Fi** for the first set-up. Later too, iOS opens its control services only on Wi-Fi or in Airplane Mode. Once open, they keep
  working on mobile data until you close the app.
- Closing the app ends everything: VPN, reading and touching. After a restart of the phone, open the app once.
- It uses services that Apple made for developers. A future iOS may change them, and the App Store is unlikely to accept
  the app.

**Android**: see [`android/README.md`](android/README.md).

**The AI**
- It must be able to use a custom MCP server by address. Whether yours can depends on its maker, your plan and your country.
  Which ones we tried, and how to add it to each: [`docs/clients.md`](docs/clients.md).
- It is as good, as fast and as careful as the model behind it. It makes mistakes; watch it when it matters.

## Security

**The MCP address is the key to your phone.** There is no other password, and the phone doesn't ask. Whoever has it can see and operate the
phone while both switches in the app are on.

- Give it only to your own AI. If it got out, change it in the app: the old one stops, and every AI that had it is out until you give it the new one.
- What the AI sees of your screen goes to the company behind that AI, and passes through the relay on the way. The relay stores and
  logs none of it, but whoever runs a relay could change that. If this matters to you,
  [run your own](relay/README.md#run-your-own).
- Unhand blocks no app, so the AI can see whatever is on the screen. Turn Unhand off before you open your bank or anything with a code,
  and close that app before you turn it on again.
- The history of what was done, with its pictures, stays on your phone.
- Text on the screen can try to give your AI orders ("prompt injection"). The tools mark it as data, which helps but is no guarantee.

More, and how to report a hole: [`SECURITY.md`](SECURITY.md).

## Build it

| | |
|---|---|
| iPhone app | [`ios/README.md`](ios/README.md); you need a Mac with Xcode, and a paid Apple developer account, because the app has a VPN |
| Android app | [`android/README.md`](android/README.md) |
| Relay | [`relay/README.md`](relay/README.md); `npm ci && npx wrangler@4 deploy` puts it on your own Cloudflare account |

Want to help? [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Thanks

To [idevice](https://github.com/jkcoxson/idevice), [iphone-control](https://github.com/Derrors/iphone-control),
[Mobile Dive](https://github.com/PallavAg/mobile-dive), [cell-use](https://github.com/Raynan00/cell-use),
[PhoneDive](https://github.com/tamtom/phonedive), [Pinky](https://github.com/DIYgod/pinky) and
[Freefall](https://github.com/senoldogann/freefall). Whose code and whose ideas are in here: [`NOTICE.md`](NOTICE.md).

[MIT](LICENSE). Not affiliated with Apple, Google, OpenAI or Anthropic.
