# PhoneConnector design

What the app looks like, how it behaves and what it says, on iOS, Android and the web.

| File | What it is |
|---|---|
| `tokens.json` | Colour, type, spacing, shape, motion. The source: edit here |
| `copy.json` | Every string, English and Vietnamese. The source: edit here |
| `sync.mjs` | `node design/sync.mjs` checks contrast and writes the tables below, `mockups/tokens.css` and `mockups/copy.js` |
| `mockups/index.html` | Every screen and state. Open it in a browser |
| `brand/` | Icon and wordmark |

Contents: [1 Decision](#1-the-decision) · [2 Principles](#2-principles) · [3 Colour](#3-colour) · [4 Type](#4-type) · [5 Space, shape, material](#5-space-shape-material) · [6 Motion and haptics](#6-motion-and-haptics) · [7 Icons](#7-icons) · [8 Components](#8-components) · [9 Screens and states](#9-screens-and-states) · [10 Onboarding logic](#10-onboarding-logic) · [11 SwiftUI](#11-swiftui-notes) · [12 Compose](#12-compose-notes) · [13 Web](#13-web-notes) · [14 Voice and tone](#14-voice-and-tone) · [15 Copy](#15-copy) · [16 Proposals](#16-proposals)

## 1. The decision

**Geist foundations on native controls.** The typeface, neutral scale and restraint come from [Geist](https://vercel.com/geist), Vercel's design system. Navigation, switches, sheets, alerts and gestures are the platform's own: Liquid Glass on iOS, Material 3 on Android. On top sits one idea of our own, **the line** (section 2).

| Candidate | Looks right to people who use AI daily | Native on both phones | Font we may ship | Work without a dependency | Verdict |
|---|---|---|---|---|---|
| **Geist** | Yes. They see it in the tools they use | It is only foundations, so native controls stay | Geist and Geist Mono, OFL 1.1, full Vietnamese | Yes: 5 font files and a colour table | **Chosen** |
| Apple HIG only | Correct, but it looks like Settings, which is where we are now | iOS only | SF may not be used on Android or the web | Yes | We use its controls and its rule that glass belongs to navigation, not content |
| Material 3 Expressive | Reads as a Google app on iPhone | Android only | Roboto Flex, OFL | Yes on Android | We use its components, themed. Dynamic colour is off |
| Linear | Yes, but it is Linear's own look, and not published as a system | They rebuilt glass themselves for it | Inter, OFL | No: large custom work | We take one lesson: structure is felt, not seen |
| Radix / shadcn | Yes on the web | Web components only | None of its own | Would have to be ported | Same neutral look, less to build on |
| Carbon | Enterprise software | Web first | IBM Plex, OFL | Heavy | Wrong tone |
| Primer | Reads as GitHub | Web first | System fonts | Would have to be ported | Someone else's brand |

Seen in the neighbourhood: ChatGPT, Raycast, Tailscale and Linear are all nearly monochrome, and let one mark carry the brand. Purple gradients, sparkles and glowing orbs are the uniform of AI apps, so we use none. Tailscale puts its switch at the top of the first screen and the state next to it, and so do we.

PhoneConnector is not connected with Vercel. We use the font under its licence and follow the method. Our names and roles are our own.

## 2. Principles

1. **The line.** The product is a connection with two switches in it: *this phone — Allow control — MCP on — your AI*. We draw exactly that. The line is solid where commands can pass and cut where they can't, so one look says what works and where it stops. The same line shows the steps of onboarding, the legs of the test and the calls of a conversation. It is the one thing people should remember, so nothing else competes with it.
2. **Colour means state.** Teal: it works. Amber: you have something to do. Red: it failed, or it deletes. Everything else, the main button included, is black, white and grey. Never use teal as decoration.
3. **Nothing moves unless something happens.** No loops, no idle glow. People watch what an app like this does to their battery. A ring leaves the dot once for each call the AI makes, because that is news.
4. **Say what is true, where it matters.** What is needed, what it costs and what goes through the relay stand next to the button they concern, not in a policy.
5. **Every problem has a next step.** A state that is not good always shows the reason in one sentence and the one button that helps.

## 3. Colour

Light and dark follow the system. There is no setting for it.

<!-- colours -->
| Role | Light | Dark | Use |
| --- | --- | --- | --- |
| `page` | #FAFAFA | #0A0A0A | Behind everything |
| `surface` | #FFFFFF | #161616 | Cards, grouped rows, sheets |
| `raised` | #F2F2F2 | #212121 | On a surface: address chip, code, secondary button, segmented track |
| `hairline` | #EBEBEB | #2B2B2B | 1 px card edge and row separators. Decoration only |
| `outline` | #8F8F8F | #7A7A7A | An edge that carries meaning: switch off, empty node, cut line. At least 3:1 |
| `ink` | #171717 | #EDEDED | Main text, icons, fill of the primary button |
| `onInk` | #FFFFFF | #0A0A0A | On ink |
| `ink2` | #4D4D4D | #A1A1A1 | Explanations, status detail |
| `ink3` | #6B6B6B | #8F8F8F | Times, captions, footers |
| `live` | #00786A | #00CFB7 | Text and icons that say: it works, the AI can reach the phone |
| `liveFill` | #00927F | #009E86 | Switch on, the line, the touch dot |
| `onLive` | #FFFFFF | #FFFFFF | Switch thumb and glyphs of 18 pt or more on liveFill. No small text |
| `liveSoft` | #E3F7F3 | #0B2925 | Quiet background of a live or passed state |
| `wait` | #AA4D00 | #FF9300 | The owner has something to do. Text and icons |
| `waitSoft` | #FFF6DE | #2A1700 | Background of a wait note |
| `fail` | #D8001B | #FF565F | It failed, or this deletes something. Text and icons |
| `failFill` | #D8001B | #D8001B | Android's Stop button on top of other apps |
| `failSoft` | #FFEEEF | #330A11 | Background of a failure note |
| `onFail` | #FFFFFF | #FFFFFF | On failFill |
| `brand` | #00B8A0 | #00B8A0 | The dot in the mark and the icon. Nowhere else |
| `scrim` | #00000066 | #000000A6 | Behind sheets and alerts that we draw |
<!-- /colours -->

`sync.mjs` checks these pairs and fails if one is below its limit (4.5 for text, 3 for shapes):

<!-- contrast -->
| Pair | Light | Dark | At least |
| --- | --- | --- | --- |
| `ink` on `page` | 17.2 | 16.9 | 4.5 |
| `ink` on `surface` | 17.9 | 15.5 | 4.5 |
| `ink` on `raised` | 16.0 | 13.8 | 4.5 |
| `onInk` on `ink` | 17.9 | 16.9 | 4.5 |
| `ink2` on `page` | 8.1 | 7.7 | 4.5 |
| `ink2` on `surface` | 8.5 | 7.0 | 4.5 |
| `ink2` on `raised` | 7.6 | 6.2 | 4.5 |
| `ink3` on `page` | 5.1 | 6.1 | 4.5 |
| `ink3` on `surface` | 5.3 | 5.6 | 4.5 |
| `ink3` on `raised` | 4.8 | 5.0 | 4.5 |
| `live` on `page` | 5.2 | 10.0 | 4.5 |
| `live` on `surface` | 5.4 | 9.1 | 4.5 |
| `live` on `raised` | 4.8 | 8.1 | 4.5 |
| `live` on `liveSoft` | 4.8 | 7.8 | 4.5 |
| `wait` on `page` | 5.3 | 8.9 | 4.5 |
| `wait` on `surface` | 5.6 | 8.1 | 4.5 |
| `wait` on `waitSoft` | 5.2 | 7.7 | 4.5 |
| `fail` on `page` | 5.1 | 6.4 | 4.5 |
| `fail` on `surface` | 5.3 | 5.8 | 4.5 |
| `fail` on `failSoft` | 4.8 | 5.7 | 4.5 |
| `onFail` on `failFill` | 5.3 | 5.3 | 4.5 |
| `ink` on `waitSoft` | 16.6 | 14.7 | 4.5 |
| `ink` on `failSoft` | 16.0 | 15.0 | 4.5 |
| `ink` on `liveSoft` | 16.1 | 13.2 | 4.5 |
| `liveFill` on `surface` | 3.9 | 5.4 | 3 |
| `liveFill` on `page` | 3.7 | 5.9 | 3 |
| `onLive` on `liveFill` | 3.9 | 3.4 | 3 |
| `outline` on `surface` | 3.2 | 4.2 | 3 |
| `outline` on `page` | 3.1 | 4.6 | 3 |
<!-- /contrast -->

- State never depends on colour alone: each has its own glyph (section 8.2) and words.
- `liveFill` and `onLive`: shapes and large glyphs only. Text in teal is `live`.
- Cards: `surface` on `page` with a 1 px `hairline`. No shadow.
- iOS and Android asset names are the role names above. Do not write hex values in views.

## 4. Type

Geist for everything, Geist Mono for what a machine reads or writes: the address, tool names, times, sent and returned text. Never mono for decoration.

<!-- type -->
| Style | Font | Size / line | Weight | Tracking | Use |
| --- | --- | --- | --- | --- | --- |
| `display` | Geist | 32 / 38 | 600 | -0.96 | Onboarding titles |
| `title` | Geist | 26 / 32 | 600 | -0.65 | The sentence at the top of Home, screen titles |
| `headline` | Geist | 17 / 23 | 600 | -0.17 | Switch names, card titles, navigation bar title |
| `body` | Geist | 16 / 23 | 400 | -0.08 | Text, rows |
| `button` | Geist | 16 / 20 | 500 | -0.08 | All buttons |
| `detail` | Geist | 14 / 20 | 400 | 0 | Second line of a row, footers, notes |
| `label` | Geist | 13 / 18 | 500 | 0 | Section headers, badges |
| `code` | Geist Mono | 14 / 20 | 400 | 0 | The address, tool names, what was sent and returned |
| `stamp` | Geist Mono | 12 / 16 | 400 | 0 | Times and durations |
<!-- /type -->

- **The size is fixed.** Text does not follow the system's text size. This is an owner's decision. In return only times and section headers are set below 14, every text pair is at least 4.5:1, and every control has a spoken label.
- Weights: 400, 500, 600. No italics, no all-caps, no letter-spaced labels.
- Sentence case everywhere, also on buttons.
- Vietnamese stacks accents (Ể, Ộ). Keep the line heights above. Never clip a line to its size.
- The two languages are about equally long overall, but single labels can be much longer in one of them. Buttons take the full width, rows wrap to two lines, and nothing is cut off except the address (in the middle).
- Digits that change or stand in columns: Geist Mono, or `monospacedDigit()` / `fontFeatureSettings = "tnum"`.

Files: <https://github.com/vercel/geist-font> v1.10.0. Take the five static `.ttf` named in `tokens.json` (about 0.7 MB) and ship `OFL.txt` with them. Checked: both families contain every Vietnamese letter.

## 5. Space, shape, material

<!-- space -->
| Token | Values |
| --- | --- |
| `space` | 1 **4** · 2 **8** · 3 **12** · 4 **16** · 5 **20** · 6 **24** · 8 **32** · 10 **40** · 12 **48** |
| `layout` | margin **20** · cardPadding **16** · cardGap **12** · sectionGap **28** · rowMin **52** · touchMinIos **44** · touchMinAndroid **48** · rail **24** · railGap **14** |
| `radius` | chip **10** · inner **14** · card **22** · sheet **32** · full **999** |
| `stroke` | hairline **1** · line **2** · ring **2** |
<!-- /space -->

- One column, `layout.margin` at the sides. Text and cards start at the same x.
- 12 between cards that belong together, 28 between sections.
- iOS cards inside a `List` keep the system's own corner radius. `radius.card` is for cards we draw ourselves, for Android and for the web. An inner corner is always smaller than the one around it.
- **iOS material:** Liquid Glass only where the system puts it: navigation bar buttons, menus, alerts, sheets. Cards, rows and the primary button are opaque.
- **Android material:** opaque surfaces, no tonal elevation tint, no blur.
- Portrait only. Everything scrolls. The main button of an onboarding step is pinned to the bottom, over a fade of `page`.

## 6. Motion and haptics

<!-- motion -->
| Token | ms | Curve | Use |
| --- | --- | --- | --- |
| `tap` | 120 | 0.2, 0, 0, 1 | Pressed state: scale 0.98 and 88 % opacity |
| `change` | 220 | 0.2, 0, 0, 1 | Colour, text and icon of a state |
| `line` | 420 | 0.3, 0, 0, 1 | The line fills or breaks, from the phone to the AI |
| `touch` | 700 | 0, 0, 0.2, 1 | The ring of a touch: scale 1 to 2.2, opacity 0.5 to 0. Once per call, never in a loop |
| `push` |  |  | Screens: the system's own transition |
<!-- /motion -->

With Reduce Motion (iOS) or animations off (Android): the ring of a touch and the growing line become a 150 ms fade.

| Moment | iOS | Android |
|---|---|---|
| Switch turned | the system's own | `ToggleOn` / `ToggleOff` |
| Address copied | `.success` | `Confirm` |
| Step finished: paired, ready, test passed | `.success` | `Confirm` |
| Something failed while the owner watches | `.error` | `Reject` |
| Asking before a deletion | `.warning` | none |
| A call by the AI | none | none |

## 7. Icons

SF Symbols on iOS, weight medium, `hierarchical` off. Material Symbols Rounded on Android, weight 400, fill 0 (fill 1 where noted). Size 20 in rows, 17 in buttons, always `ink` or the colour of the state. No icon tiles, no coloured squares behind icons.

SF Symbols may only be used on Apple's platforms, so the mockups draw Material Symbols (Apache 2.0) for both.

| Use | SF Symbol | Material Symbol |
|---|---|---|
| Settings | `gearshape` | `settings` |
| Talk to AI | `waveform` | `graphic_eq` |
| Add to your AI | `plus.circle` | `add_circle` |
| Test | `hand.tap` | `touch_app` |
| Copy / copied | `doc.on.doc` / `checkmark` | `content_copy` / `check` |
| Share | `square.and.arrow.up` | `share` |
| Send to another device | `laptopcomputer.and.iphone` | `devices` |
| Change address | `arrow.triangle.2.circlepath` | `sync` |
| Pair | `iphone.and.arrow.forward` | — |
| This phone | `iphone` | `smartphone` |
| Your AI | `bubble.left.and.text.bubble.right` | `forum` |
| VPN | `network` | — |
| Accessibility | — | `accessibility_new` |
| Background use | — | `battery_charging_full` |
| Wi-Fi / none | `wifi` / `wifi.slash` | `wifi` / `wifi_off` |
| Developer Mode | `hammer` | — |
| Password | `lock` | `lock` |
| History | `clock.arrow.circlepath` | `history` |
| Delete | `trash` | `delete` |
| Language | `globe` | `language` |
| Source code | `chevron.left.forwardslash.chevron.right` | `code` |
| Licences | `doc.text` | `description` |
| Data | `hand.raised` | `privacy_tip` |
| Setup guide | `list.bullet.rectangle` | `checklist` |
| Opens a web page | `arrow.up.right` | `arrow_outward` |
| Goes to a screen | the system's chevron | `chevron_right` |
| Stop (Android bar) | — | `stop` (fill 1) |

What a call did, in History:

| Tool | SF Symbol | Material Symbol |
|---|---|---|
| `phone_read` | `text.viewfinder` | `text_snippet` |
| `phone_screenshot` | `camera.viewfinder` | `screenshot_monitor` |
| `phone_wait` | `hourglass` | `hourglass_empty` |
| `phone_apps`, `phone_open`, `phone_close` | `square.grid.2x2` | `apps` |
| `phone_touch` | `hand.tap` | `touch_app` |
| `phone_button` | `button.horizontal` | `radio_button_checked` |
| `phone_type` | `keyboard` | `keyboard` |
| `phone_clipboard` | `doc.on.clipboard` | `content_paste` |
| anything else | `circle` | `circle` |

The AIs appear by name only. Their logos are not ours to ship.

### Brand files

The mark is one line that bends into a P around the dot of a touch.

| File | For |
|---|---|
| `brand/icon.svg`, `icon-1024.png` | App icon, square and without alpha: the system cuts the corners. One icon for light and dark |
| `brand/android-foreground.svg`, `android-monochrome.svg` | Layers of 108 dp, inside the 66 dp that no launcher cuts. Background: flat `#0A0A0A` |
| `brand/mark.svg` | The mark alone, in `currentColor` with the dot in `brand` |
| `brand/wordmark-light.svg`, `wordmark-dark.svg` | For light and dark backgrounds. Letters are outlines, no font needed |

Keep a space of one dot around the mark. Below 24 px use the mark without the word. Don't recolour, tilt or animate it.

## 8. Components

### 8.1 Buttons

| | Look | Size | Pressed | Disabled | Busy |
|---|---|---|---|---|---|
| **Primary** | fill `ink`, text `onInk`, full width. One per screen | 52 high, capsule | scale 0.98, 88 % | 35 % opacity | spinner in `onInk` in place of the text, the width stays |
| **Secondary** | fill `raised`, text `ink` | 52 high, or 40 inside a card | same | same | same |
| **Plain** | text `ink`, 500 | 44 / 48 touch height | 60 % | same | — |
| **Fix** | secondary, 40 high, under the reason of a problem | | same | | |
| **Destructive** | plain, text `fail`. Only in alerts, swipes and the toolbar of History | | | | |

A button says what happens: "Start pairing", "Copy address". After it, the state uses the same word.

### 8.2 The node

24 × 24, on the rail at the left. It is the dot of a touch, and the counter of the P in our mark.

| State | Drawing | Used for |
|---|---|---|
| **live** | dot 10 in `liveFill` inside a 2 pt ring 22 in `liveFill` | ready, on |
| **passed** | disc 22 in `liveFill` with a check in `onLive` | a finished step, a leg of the test that works |
| **busy** | the system's small spinner | starting, connecting, testing |
| **wait** | ring in `wait` with a "!" in `wait` | the owner has to do something: needs Wi-Fi, pair again, VPN question |
| **fail** | disc in `fail` with a "×" in `surface` | an attempt that failed |
| **off** | ring in `outline`, empty | switched off, or waiting for the switch above |
| **next** | ring in `outline` with the step's number in `ink2` | a step still to come |
| **current** | ring in `ink` with the number in `ink` | the present step |
| **unknown** | ring in `outline` with "?" | test: can't be known |

### 8.3 The line

A 2 pt vertical stroke that joins the nodes, 24 wide rail, 14 between rail and text.

- **Solid `liveFill`** between two points when commands can pass there. **Dashed `outline`** (3 on, 4 off) when they can't.
- Home, top to bottom: *This iPhone* → **Allow control** → **MCP on** → *Your AI*. Control off or not ready: every part is dashed. Control ready but MCP off: solid up to MCP, dashed after it.
- When a switch goes on, the solid part grows downward (`motion.line`). When it goes off, it turns dashed at once: stopping must look immediate.
- When `calls` in the status goes up, one ring leaves the live node of *MCP on* (`motion.touch`).
- For steps, the test and the calls of a conversation the line is solid `hairline`, `liveFill` where passed.

### 8.4 The two switches

Card with the line at the left. For each switch: name in `headline`, the system's switch at the right (track `liveFill` when on), below it the state in `body` 500 and one sentence in `detail`, then a Fix button if there is one. The whole head row is the touch target.

The state line changes in place. It never pushes a toast or an alert.

### 8.5 Address card

Inside the same card, at the end of the line under *Your AI*: the address in `code` on `raised`, radius `inner`, one line, cut in the middle. **Copy address** (secondary, 40 high) with *Share* as a 40 round button beside it. Copied: check and "Copied" for 3 s, haptic. Below in `detail`/`ink3`: the warning that anyone with the address can use the phone. Always visible: the address is a key.

With MCP off the address stays readable and can be copied.

Copying (iOS) puts it on the clipboard for ten minutes. On Android mark the clip as sensitive (`ClipDescription.EXTRA_IS_SENSITIVE`).

### 8.6 Step card

Rail with numbered nodes. Title in `headline` (or `body` where a step is one sentence), explanation in `detail`/`ink2`. What a step needs stands in the step: its Copy, Share or Open button (40 high), not below the card. Where the owner must find something in Settings, a small drawing of it follows: a search field with the word in it, a row with its name. Drawn with our own tokens, no screenshots of iOS.

### 8.7 Rows

52 high at least, icon 20, title `body`, optional second line `detail`/`ink2`, chevron. Separators `hairline`, starting at the text.

**Conversation:** title (two lines at most) `body` 500; below, `detail`/`ink2`: `ChatGPT · yesterday · 14 calls`; `2 failed` in `fail`. Swipe either way: Delete. On Android a long press also offers Delete.

**Call:** time in `stamp`/`ink3`, node of 8 pt on the line (`liveFill` or `fail`), what it did in `body`, why in `detail`/`ink2`, an error in `detail`/`fail` with two lines at most.

### 8.8 Notes

A short remark that belongs to what is above it. Radius `inner`, padding 14, icon 17, text `detail`.
`waitSoft` with a `wait` icon: something to know before you go on. `failSoft` with `fail`: what went wrong. `raised` with `ink2`: neutral. Text is `ink` in all three.

### 8.9 Empty, loading, error

- **Empty** (History): one sentence in `ink2` where the rows would be. No picture.
- **Loading** under a second: nothing. Longer: a busy node beside the words. The 20 MB download has no percentage in the code, so show a spinner and "About 20 MB, only once", not an invented bar.
- **Error**: in place, with its reason and Fix button. An alert only before something is deleted or replaced.

### 8.10 Sheets and alerts

- Alerts are the system's (`.alert`, `AlertDialog`): Change address, Delete all.
- *Pair again*, *Setup guide*: full-screen cover with a close button. *Where your data goes*: a page.
- No custom toasts on iOS. On Android a `Toast` only when the app is not in front (Talk to AI).

### 8.11 Android's Stop bar

Over every app while an AI works, top centre, below the status bar: capsule 44 high in `ink` (`onInk` text, `detail` 500), live node, "ChatGPT is using this phone", and at the right a separate capsule in `failFill` with "Stop". The whole bar stops, not only the red part. It turns *Allow control* off, stays 30 s after the last command, and has `shadow.floating`.

## 9. Screens and states

Mockup names in brackets.

### Home (`home-*`)

1. Bar: mark and wordmark at the left, gear at the right.
2. One sentence in `title`: can the AI use this phone?
3. Card: the line, the two switches, the address.
4. Card: *Talk to AI*. On iOS with a second row to set up voice.
5. Card: *Add to your AI* · *Test the connection* (disabled while either switch is off).
6. *History*: the last five conversations and *See all*.

If onboarding was left before its end, *Finish setting up* stands between 2 and 3.

The sentence, first match wins:

| When | Sentence |
|---|---|
| Android: a command runs | `home.live.ai` |
| `step == .paused` | `home.paused` |
| `problem != nil`, or `phone` is `mobile-data`, `pairing-rejected` or another reason; Android: accessibility off | `home.action` |
| `isLoadingImage`, no status yet, `isStarting` | `home.starting` |
| `!isOpen` | `home.closed` |
| `network == "none"` | `home.offline` |
| `relay != "ready"` | `home.relay` |
| otherwise | `home.live.ios` / `home.live.android` |

**Allow control**, iOS (order as in `ControlSection.state`):

| Condition | Node | State | Sentence | Button |
|---|---|---|---|---|
| paused | off | `control.off` | `control.off.body` | |
| `problem` | fail | `control.problem` | `why.*` | Try again |
| `isLoadingImage` | busy | `control.loading` | `control.loading.body` | |
| no status, `isStarting` | busy | `control.starting` | `control.asking` if `isAsking` | |
| `ready`, network `none` | live | `control.airplane` | `control.airplane.body` | |
| `ready` | live | `control.ready` | `control.ready.body.ios` | |
| `mobile-data` | wait | `control.wifi` | `why.mobile-data` | |
| `pairing-rejected` | wait | `control.pairAgain` | `why.pairing-rejected` | Pair again |
| anything else | fail | `control.unreachable` | `why.*` | Try again |

**Allow control**, Android: off → as above. Accessibility off → wait, `control.access`, button *Open Accessibility*. Ready → live, `control.ready`; if background use is not allowed, add the note `control.battery` with *Allow background use*.

**MCP on**, both (order as in `CallsSection.state`):

| Condition | Node | State | Sentence |
|---|---|---|---|
| off | off | `mcp.off` | `mcp.off.body` |
| control not on, or a problem | off | `mcp.waitControl` | |
| network `none` | busy | `mcp.waitNetwork` | |
| relay `ready` | live | `mcp.on` | `mcp.on.body` |
| relay anything else | busy | `mcp.connecting` | the reason, if there is one |

### Others

| Screen | States |
|---|---|
| Test (`test-*`) | running, passed, failed (one leg red, later ones "The parts above have to work first."), missed the button. *Try again* disabled while running |
| Add to your AI (`guide`, `guide-*`) | first the list: ChatGPT, Claude, Claude Code, Codex, Gemini, Another AI. They are not equals, and the line below each name says so. Then the steps for that one only, the address (or the command with the address in it) in step 1. Limits in a note below. Facts from [`docs/clients.md`](../docs/clients.md) |
| Voice (`voice`) | one page, iOS. Android: *Make it your phone's assistant*, only if the role works |
| History (`history`, `history-empty`, `history-delete`) | list, swipe, ask before *Delete all*. Closes itself when the last one is gone |
| Conversation (`conversation`) | calls on the line, reloads every 2 s, *Share* gives `calls.jsonl` |
| Call (`call`, `call-error`, `call-gone`) | with screenshot, failed, screenshot deleted |
| Settings (`settings`) | new. Connection, Voice, Language, About |

*Language* opens the system's page for this app (iOS: `UIApplication.openSettingsURLString`; Android 13+: `ACTION_APP_LOCALE_SETTINGS`, below it hide the row). No language switch of our own.

## 10. Onboarding logic

For someone who has never heard of MCP. The rules: **the fewest taps possible** (no page that only says "done": when the app sees that a step is finished, it goes on by itself), **every tap outside the app is announced before it comes, with a drawing of it**, **one thing to do per page**, **the button does the tedious part** (copies the word, then opens Settings), and **no step counts as done before the app has seen it work**.

iOS: Welcome → What it does → **1 Check** → **2 Pair** → **3 Start** (allow the VPN, first download, test) → **4 Connect** (which AI, then its steps) → **5 First request**, which is also the end.
Android: Welcome → What it does (and what you need) → **1 Accessibility** → **2 Background** → **3 Test** → **4 Connect** → **5 First request**, which is also the end.

The numbered steps show at the top as a small horizontal line with 5 nodes, and as `common.step` in `detail`/`ink2` above the title of every numbered page. VoiceOver reads it once.

- **The phone first, then the AI.** The test needs no AI. With it done, whatever fails later is on the AI's side.
- **Pair has two faces.** Before *Start pairing* the page says what will happen, without drawings, and fits one screen. While it waits it shows only what to do in Settings. *Copy the name, open Settings* puts {page} on the clipboard, then opens Settings.
- **Goes on by itself:** paired → the VPN page, with the note `ob.pair.done.*` on top; the first start is ready → test; accessibility on → background; background allowed → test. It never does so when the owner went *back* to such a page: then *Continue* stands there. After the test there is *Continue* always, as the result is worth a look.
- **Drawn before it comes:** the question about the local network, the VPN question, Android's warning about full control, Android's question about the background, the switch, the row and the ⋮ menu in Settings, and the fields on ChatGPT's and Claude's pages. Drawn with our tokens (`.drawn`, `.asks`), the button to choose filled with `ink`, hidden from VoiceOver / TalkBack where the text says the same. The words are the system's own. Gemini's page we have not seen, so it has no drawing.
- **Android's way back.** *Open Accessibility* leads to the list of services: Android keeps the direct page for system apps. When the service starts during setup, it brings the app to the front.
- **Connect asks which AI first.** A tap on a row opens the steps for that one. The choice is stored: the first request, Voice and *Add to your AI* use it. For ChatGPT, Claude and Gemini one button copies the address and opens the page; *Share* beside it is for the computer. Claude Code and Codex get a ready command: `claude mcp add --transport http --scope user phone <address>` and `codex mcp add phone --url <address>`. A command is as secret as the address: same clipboard rules, never in a log.
- **First request.** One sentence to send. *Copy it, open ChatGPT* does both; for an AI on a computer, or another one, the button only copies. The page waits for a call in the history that is not the app's own test, and then turns into the last page: who called, its latest three calls, what is good to know, on iOS after ChatGPT a row to *Voice*, and one button to Home. In onboarding any earlier call counts; when the guide is opened again, only one made since the page appeared. It looks when the app comes to the front and whenever `calls` goes up. *Nothing happens?* stands below from the start, three lines, no timer.
- **Resume.** Store the step reached (`setup` in `UserDefaults` / `SharedPreferences`), and open there. Facts beat the stored value: no pairing → Pair; accessibility off → Accessibility. The restart for Developer Mode closes the app, so opening on *Pair* with a stored step shows the note `ob.pair.back.*`, in place of the note about the restart.
- **Who sees it.** A new install. If there is a pairing but no stored step (an update of the present app), treat it as done.
- **Leaving.** From *Test* on there is *Later*. It leads to Home, where *Finish setting up* names the next step (`home.finish.*`). Before that the app can do nothing yet, so there is no way past.
- **Starting the VPN.** `Model.run()` turns the tunnel on by itself once there is a pairing. During onboarding hold that back until *Add the VPN* is tapped, so that the system's question comes after our explanation.
- **Check** updates live. iOS below 27: the row turns to `fail` and Continue is disabled. No Wi-Fi: `wait`, disabled until it is there.

| Step | Can go wrong | Shown as |
|---|---|---|
| Pair | `no-wifi`, `local-network`, `stopped` (also after 4 min) | fail note above the steps, button *Start pairing*. For `local-network` also *Open Settings* |
| Pair | not found in Settings | note `ob.pair.missing.*` as soon as it is waiting |
| Pair | switch was off, restart | note `ob.pair.restart.*` before starting, step 2 while waiting, `ob.pair.back.*` after |
| VPN | `vpn-refused`, `vpn` | fail note, *Try again* |
| Start | `download`, `restart-needed`, `pairing-service-not-found`, `mobile-data`, `pairing-rejected` | the leg turns to fail (or wait), `why.*` under it, *Try again* or *Pair again* |
| Accessibility | "Restricted setting" (Android 13 and later) | Once the owner came back from Settings and the service is still off, note `a.restricted.*` with *Open App info* above the steps (`ob-access-blocked`), and it stays until the service is on. If the app-op can be read after all, `a.restricted.first` announces it before the owner leaves (`ob-access-first`) |
| Background | refused | goes on with *Not now*; Home keeps the note |
| Test | any leg | as on the Test page; *Later* goes on |
| First request | nothing comes | *Nothing happens?*: how to pick it in this AI's chat, phone unlocked, add it again |

*Pair again* from Settings opens only step 2, and returns. *Setup guide* opens everything from Welcome, with a close button.

## 11. SwiftUI notes

- **Fonts:** `Font.custom("Geist-Medium", fixedSize: 16)`. List the files in `UIAppFonts`. Geist's own line is 1.3 em. Where the token is looser, add `.lineSpacing(line - size * 1.3)`. For `display` and `title`, which are tighter, use the exact line height of iOS 26 (`.lineHeight(.exact(points:))`; check it against the SDK), or keep the font's own. Keep `.dynamicTypeSize(.large)` on the root for the system's parts.
- **Bar titles:** inline, set through `ToolbarItem(placement: .principal)` in `headline`; keep `.navigationTitle` for the back button and VoiceOver. No large titles.
- **Home is a `List`** (`.insetGrouped`, `.scrollContentBackground(.hidden)`, `page` behind it, `.listRowBackground(surface)`): swipe to delete works there today and must stay.
- **The card with the line** is one row. Draw the rail per part: a `VStack` of segment, node, segment, the segments with `frame(maxHeight: .infinity)`. No geometry needed. Dashes: `StrokeStyle(lineWidth: 2, dash: [3, 4])` on a `Path`.
- **Switches:** `Toggle` with `.tint(.liveFill)`. Give each its own label. In one list row, two toggles need no button style, but buttons beside them need `.buttonStyle(.borderless)` or our own style, or the whole row fires them.
- **Primary button:** own `ButtonStyle`, an `ink` capsule. Not `.glassProminent`: its white label is unreadable on the light ink of dark mode.
- **Pinned button:** `.safeAreaInset(edge: .bottom)`.
- **Glass:** comes with the toolbar. Do not call `glassEffect` in content.
- **List of AIs:** rows as in 8.7, no icons. On iOS a tap pushes the steps.
- **Haptics:** `.sensoryFeedback(_:trigger:)`.
- **Talk to AI on Home:** the same as the intent: `model.talk()`, then open `https://chatgpt.com/voice`.
- Root: `.tint(.ink)`, so that nothing turns blue. Remove `AccentColor` or set it to `ink`.
- Drop `.environment(\.locale, "vi")`: dates follow the app's language.

## 12. Compose notes

`MaterialTheme(colorScheme, typography, shapes)` and nothing else. Dynamic colour off.

| Material role | Ours |
|---|---|
| `primary` / `onPrimary` | `ink` / `onInk` |
| `background`, `surface` / `onSurface` | `page` / `ink` |
| `surfaceContainerLow`, `surfaceContainer` | `surface` |
| `surfaceContainerHigh`, `surfaceContainerHighest`, `secondaryContainer` / `onSecondaryContainer` | `raised` / `ink` |
| `onSurfaceVariant` | `ink2` |
| `outline` / `outlineVariant` | `outline` / `hairline` |
| `error` / `onError` / `errorContainer` / `onErrorContainer` | `fail` / `surface` / `failSoft` / `ink` |
| `surfaceTint` | transparent |
| none: `live`, `liveFill`, `liveSoft`, `wait`, `waitSoft`, `ink3` | a small `LocalColors` data class |

- **Fixed text size:** set `fontScale = 1f` on the `Configuration` in `attachBaseContext`. Changing `LocalDensity` misses dialogs and sheets, which bring their own.
- Set `includeFontPadding = false` and `LineHeightStyle(Center, None)`.
- **Bar:** `TopAppBar` in `page`, title in `headline`, no colour change on scroll. Home: mark and wordmark instead of a title.
- **Cards:** `Surface(shape = 22.dp, border = 1.dp hairline)`, 20 at the sides, one `LazyColumn`.
- **Switch:** Material 3 `Switch`; checked track `liveFill`, thumb `onLive`; unchecked track `raised`, border and thumb `outline`. No icon in the thumb.
- **Buttons:** `Button` / `FilledTonalButton`, height 52, `CircleShape`.
- **List of AIs:** rows as in 8.7, no icons.
- **The line:** `Modifier.drawBehind` on each part with `PathEffect.dashPathEffect`.
- **Swipe to delete:** `SwipeToDismissBox`, `fail` behind.
- **Edge to edge**, and predictive back on. Portrait locked in the manifest.
- **App icon:** adaptive: background, foreground and monochrome layers in `brand/`.

## 13. Web notes

`mockups/tokens.css` has the tokens as CSS variables (`--ink`, `--live`, …), light and dark through `prefers-color-scheme`. Load Geist and Geist Mono from files in the repo (`woff2`, variable), not from a third party. Larger titles, as in [`site/site.css`](../site/site.css): 44 to 88 px at the top of a page, 32 to 48 px for a section, line height 1 to 1.06, weight 600, tracking −0.04 to −0.048 em. Use the line to explain the product: phone, two switches, AI. Text at most 68 characters wide.

## 14. Voice and tone

For people who read changelogs. Plain, exact, a little dry. Never excited.

- Say what happens, then what to do. "iPhone runs one VPN at a time: if you use another one, turn it off first."
- Short words, short sentences, "you" and "your AI". Contractions are fine.
- No "magic", "seamless", "supercharge", "powerful", no exclamation marks, no emoji, no apologies.
- Numbers instead of adjectives: "about 20 MB", "10–13% of the processor on an iPhone 14 Plus".
- Never promise what an AI will do: it *can*, or it *tries*.
- The switches are called **Allow control** and **MCP on** everywhere, also in the relay's messages to the AI.
- Names of buttons on other people's pages stay as those pages show them.
- "This iPhone" on iOS, "this phone" on Android and in shared text.
- Vietnamese: short, everyday words, "bạn" for the owner, "máy" or "iPhone này" for the phone. Keep MCP, VPN, Wi-Fi, 4G.

In the app we don't compare ourselves with Siri; that belongs on the web page.

## 15. Copy

{Braces} are filled in by the app. `enOne` in `copy.json` is the English for exactly one; Vietnamese has one form. Where one key has `.ios` and `.android`, use the one that fits.
Strings that say "phone" may say "iPhone" in the iOS app where the present Vietnamese does.

<!-- copy -->
### Common

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `common.app` | PhoneConnector | PhoneConnector | Never translated, always one word |
| `common.continue` | Continue | Tiếp tục |  |
| `common.cancel` | Cancel | Huỷ |  |
| `common.back` | Back | Quay lại | Spoken label of the back arrow (Android) |
| `common.close` | Close | Đóng |  |
| `common.done` | Done | Xong |  |
| `common.later` | Later | Để sau |  |
| `common.retry` | Try again | Thử lại |  |
| `common.openSettings` | Open Settings | Mở Cài đặt |  |
| `common.copy` | Copy | Sao chép |  |
| `common.copied` | Copied | Đã sao chép | For 3 s, then back |
| `common.share` | Share | Chia sẻ |  |
| `common.delete` | Delete | Xoá |  |
| `common.ready` | Ready | Sẵn sàng |  |
| `common.step` | Step {n} of {total} | Bước {n}/{total} | Above the title of each numbered page. VoiceOver / TalkBack read it for the line of steps |

### Onboarding · Welcome (both)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.welcome.title` | Your AI can use your phone. | AI của bạn dùng được điện thoại của bạn. |  |
| `ob.welcome.body` | The AI you already use reads the screen, then taps, types and opens apps for you. Ask by typing, or just say it. | AI bạn đang dùng đọc màn hình rồi bấm, gõ, mở app thay bạn. Bạn gõ chữ hoặc nói đều được. |  |
| `ob.welcome.facts` | Open source. No computer, no account with us. | Mã nguồn mở. Không cần máy tính, không cần tài khoản riêng. |  |
| `ob.demo.app` | Maps | Bản đồ | ob.demo.*: the drawn calls, put into did.open, did.tapOn, did.type |
| `ob.demo.search` | Search | Tìm kiếm |  |
| `ob.demo.typed` | café | cà phê |  |
| `ob.demo.filter` | Open now | Đang mở cửa |  |
| `ob.welcome.start` | Set it up | Bắt đầu cài đặt |  |

### Onboarding · What it does (both)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.does.title` | It works the way you do. | Nó dùng máy như bạn dùng. |  |
| `ob.does.body` | No integrations. If you can do it on the screen, your AI can try it. | Không cần app nào hỗ trợ sẵn. Việc bạn làm được trên màn hình thì AI thử làm được. |  |
| `ob.does.ask1` | “Find a café near me that’s open now.” | “Tìm quán cà phê gần đây còn mở cửa.” |  |
| `ob.does.ask2` | “What did I miss in my notifications?” | “Thông báo có gì mới không?” |  |
| `ob.does.ask3` | “Turn on Low Power Mode.” | “Bật Chế độ nguồn điện thấp.” | Android: “Turn on Battery Saver.” / “Bật Tiết kiệm pin.” |
| `ob.does.ask3.android` | “Turn on Battery Saver.” | “Bật Tiết kiệm pin.” |  |
| `ob.does.control.title` | You stay in control | Bạn vẫn là người quyết định |  |
| `ob.does.stop` | One switch stops everything. | Một công tắc là dừng tất cả. |  |
| `ob.does.password` | It won’t type into password fields. | Không gõ vào ô mật khẩu. |  |
| `ob.does.history` | Every step is saved in History, only on this phone. | Mọi bước đều có trong Lịch sử, chỉ lưu trên máy này. |  |
| `ob.does.privacy` | While an AI uses your phone, what’s on the screen goes to that AI through our relay, {host}. The relay passes it on and stores none of it. | Khi AI dùng máy, nội dung màn hình đi qua {host} tới AI đó. Máy chủ này chỉ chuyển tiếp, không lưu lại. | From the present footer. {host} = phoneconnector.kiennt.com, or the host the app was built with |

### Onboarding · What you need (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.needs.title` | Before you start | Trước khi bắt đầu |  |
| `ob.needs.body` | You do this once. If you leave, your place is kept. | Chỉ làm một lần. Thoát ra giữa chừng thì app vẫn nhớ chỗ. |  |
| `ob.needs.ios` | iOS 27 or later | iOS 27 trở lên |  |
| `ob.needs.ios.ok` | This iPhone has iOS {version}. | Máy này đang dùng iOS {version}. |  |
| `ob.needs.ios.bad` | This iPhone has iOS {version}. Update it in Settings › General › Software Update. | Máy này đang dùng iOS {version}. Cập nhật trong Cài đặt › Cài đặt chung › Cập nhật phần mềm. | Blocks Continue |
| `ob.needs.wifi` | Wi-Fi | Wi-Fi |  |
| `ob.needs.wifi.ok` | Connected. After setup, mobile data works too. | Đã nối. Cài xong thì dùng 4G cũng được. |  |
| `ob.needs.wifi.bad` | Not connected. Pairing needs Wi-Fi. | Chưa nối. Ghép đôi cần Wi-Fi. | Blocks Continue; changes by itself when Wi-Fi comes |
| `ob.needs.dev` | Developer Mode | Chế độ nhà phát triển |  |
| `ob.needs.dev.body` | An Apple setting that lets an app control this iPhone. If it’s off, turning it on restarts the phone. | Phần cài đặt của Apple cho phép app điều khiển iPhone này. Nếu đang tắt, bật lên thì máy khởi động lại. |  |
| `ob.needs.vpn` | No other VPN | Không dùng VPN khác |  |
| `ob.needs.vpn.body` | iPhone runs one VPN at a time, and PhoneConnector needs it. | iPhone chỉ chạy một VPN mỗi lúc, và PhoneConnector cần dùng nó. |  |
| `ob.needs.ai` | An AI that takes an address | AI nhận được địa chỉ MCP | Android: on the page What it does, under ob.needs.ai.title |
| `ob.needs.ai.body` | ChatGPT on the web, Claude, Claude Code or Codex. In ChatGPT, look for Add custom MCP server first: not every account has it. | ChatGPT bản web, Claude, Claude Code hoặc Codex. Dùng ChatGPT thì xem trước có mục Add custom MCP server không: không phải tài khoản nào cũng có. |  |
| `ob.needs.ai.title` | What you need | Bạn cần có |  |

### Onboarding · Pair (iOS). Also “Pair again”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.pair.title` | Pair this iPhone with itself | Ghép đôi iPhone với app này |  |
| `ob.pair.body` | Apple asks for this once, so that only you can let an app control your iPhone. | Apple yêu cầu bước này một lần, để chỉ có bạn mới cho app điều khiển iPhone được. |  |
| `ob.pair.s1` | Tap Start pairing | Bấm Ghép đôi |  |
| `ob.pair.s1.body` | If iPhone asks about devices on your local network, choose Allow. | iPhone hỏi về Mạng cục bộ thì chọn Cho phép. |  |
| `ob.pair.ask` | Allow “PhoneConnector” to find devices on local networks? | Cho phép “PhoneConnector” tìm các thiết bị trên mạng cục bộ? | *.ask: the question of the system, drawn before it comes. The words are the system’s |
| `ob.ask.allow` | Allow | Cho phép | iOS’s buttons. Allow is the marked one |
| `ob.ask.deny` | Don’t Allow | Từ chối |  |
| `ob.pair.s2` | Open {page} in Settings | Mở {page} trong Cài đặt | {page} is in the language of the phone: Developer Mode / Chế độ nhà phát triển |
| `ob.pair.s2.body` | The name is copied for you. | Tên mục này được sao chép sẵn. |  |
| `ob.pair.s3` | Enter your passcode, then come back | Nhập mật mã rồi quay lại đây |  |
| `ob.pair.restart.title` | iPhone may restart once | iPhone có thể khởi động lại một lần |  |
| `ob.pair.restart.body` | That happens if {page} is still off. Open PhoneConnector again after it: your place is kept. | Chỉ khi {page} đang tắt. Máy lên lại thì mở PhoneConnector, app vẫn nhớ bạn đang ở bước này. |  |
| `ob.pair.start` | Start pairing | Ghép đôi |  |
| `ob.pair.preparing` | Getting ready | Đang chuẩn bị |  |
| `ob.pair.go.title` | Now in Settings | Giờ sang Cài đặt | While it waits: only what to do in Settings |
| `ob.pair.go.body` | Three things to do there, then come back here. | Làm ba việc bên đó, rồi quay lại đây. |  |
| `ob.pair.go1` | Search for {page} | Tìm {page} |  |
| `ob.pair.go1.body` | The name is copied. Paste it into the field at the bottom, and choose the first result. | Tên đã được sao chép. Dán vào ô tìm kiếm ở dưới cùng, chọn kết quả đầu tiên. |  |
| `ob.pair.go2` | Is the switch off? Turn it on | Công tắc đang tắt thì bật lên |  |
| `ob.pair.go2.body` | iPhone restarts. Then open PhoneConnector and do this step again. | iPhone khởi động lại. Sau đó mở PhoneConnector và làm lại bước này. |  |
| `ob.pair.go3` | Tap “Pair with PhoneConnector” | Bấm “Pair with PhoneConnector” |  |
| `ob.pair.go3.body` | It’s at the bottom of that page. Enter your passcode. | Dòng này ở cuối trang đó. Nhập mật mã. |  |
| `ob.pair.go` | Copy the name, open Settings | Sao chép tên và mở Cài đặt | Copies {page}, then opens Settings |
| `ob.pair.waiting` | Waiting for you to choose PhoneConnector in Settings | Đang chờ bạn chọn PhoneConnector trong Cài đặt |  |
| `ob.pair.missing.title` | Can’t find it in Settings? | Không thấy trong Cài đặt? |  |
| `ob.pair.missing.body` | Leave this app waiting for about 10 seconds. Then close Settings completely and open it again. | Để app này chờ khoảng 10 giây, đóng hẳn Cài đặt rồi mở lại. |  |
| `ob.pair.done.title` | Paired | Đã ghép đôi | A note at the top of the VPN page. Nothing to tap: the setup goes on by itself |
| `ob.pair.done.body` | You won’t need to do this again, not even after a restart. | Không phải làm lại nữa, kể cả khi khởi động lại máy. |  |
| `ob.pair.back.title` | Welcome back | Bạn đang ở bước này |  |
| `ob.pair.back.body` | If you just turned on {page}, start pairing now. This time there’s no restart. | Nếu vừa bật {page} thì bấm Ghép đôi. Lần này máy không khởi động lại nữa. | When the app opens on this step after it was closed |
| `ob.pair.task.title` | Pairing iPhone | Ghép đôi iPhone | iOS Live Activity of BGContinuedProcessingTask |
| `ob.pair.task.body` | Find {page} in Settings | Tìm {page} trong Cài đặt |  |
| `ob.pair.task.done` | Paired | Đã ghép đôi |  |
| `ob.pair.task.done.body` | Go back to PhoneConnector | Mở lại PhoneConnector |  |

### Onboarding · Allow the VPN (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.vpn.title` | Allow the VPN | Cho phép VPN |  |
| `ob.vpn.body` | iPhone asks this next. Choose Allow, then enter your passcode. | iPhone sẽ hỏi như dưới đây. Chọn Cho phép rồi nhập mật mã. |  |
| `ob.vpn.ask` | “PhoneConnector” Would Like to Add VPN Configurations | “PhoneConnector” muốn thêm cấu hình VPN |  |
| `ob.vpn.why1` | It only leads this phone back to itself. | VPN này chỉ dẫn điện thoại về chính nó. |  |
| `ob.vpn.why2` | Traffic from your other apps does not go through it. | Mạng của các app khác không đi qua đây. |  |
| `ob.vpn.why3` | It stops when you close PhoneConnector. | Đóng PhoneConnector là VPN tắt theo. |  |
| `ob.vpn.go` | Add the VPN | Thêm VPN |  |

### Onboarding · First start (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.start.title` | Starting for the first time | Bật lần đầu |  |
| `ob.start.vpn` | VPN | VPN |  |
| `ob.start.image` | Apple’s control package | Gói điều khiển của Apple |  |
| `ob.start.image.body` | About 20 MB, once. Checked before it’s used. | Khoảng 20 MB, chỉ cần một lần. Có kiểm tra trước khi dùng. |  |
| `ob.start.phone` | iPhone’s control service | Phần điều khiển của iPhone |  |
| `ob.start.wait` | Keep this screen open. It goes on by itself. | Cứ để màn hình này mở. Xong thì app tự sang bước tiếp. |  |
| `ob.start.ready` | This iPhone is ready | iPhone này đã sẵn sàng |  |

### Onboarding · Connect your AI (both). Also “Add to your AI”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.connect.title` | Which AI do you use? | Bạn dùng AI nào? |  |
| `ob.connect.body` | Start with one. You can add others later. | Chọn một cái trước. Sau này thêm AI khác cũng được. |  |
| `ai.chatgpt` | Tried on a real iPhone. Works by voice too. | Đã chạy trên iPhone thật. Nói cũng được. | ai.*: the second line of each AI in the list. The names are not translated |
| `ai.claude` | Should work, says its help page. We haven’t tried it. | Trang trợ giúp của Claude nói dùng được. Chúng tôi chưa thử. |  |
| `ai.claudecode` | One command in the terminal. Tried with a simulated phone. | Một lệnh trong terminal. Đã thử với điện thoại giả lập. |  |
| `ai.codex` | One command in the terminal. Tried with a simulated phone. | Một lệnh trong terminal. Đã thử với điện thoại giả lập. |  |
| `ai.gemini` | USA and English only. We haven’t tried it. | Chỉ ở Mỹ và bằng tiếng Anh. Chúng tôi chưa thử. |  |
| `ai.other` | Another AI | AI khác |  |
| `ai.other.body` | If it takes a custom MCP server. | Nếu AI đó thêm được MCP server riêng. |  |
| `ob.connect.added` | I’ve added it | Tôi đã thêm xong |  |
| `ob.connect.computer` | Easier on a computer: share the address to it, and open {site} there. | Làm trên máy tính dễ hơn: gửi địa chỉ sang đó rồi mở {site}. | In the first step of ChatGPT, Claude, Gemini |
| `guide.title` | Add to your AI | Thêm vào AI |  |
| `guide.add` | Add it to {ai} | Thêm vào {ai} | Title of the steps for one AI. For another AI: guide.title |
| `guide.address` | Copy the address of this phone | Sao chép địa chỉ của máy này | The first step, with Copy and Share in it. home.address.warn stands under them |
| `guide.command` | Copy this command | Sao chép lệnh này | Claude Code, Codex. The command has the address in it |
| `guide.command.copy` | Copy command | Sao chép lệnh |  |
| `guide.command.warn` | The command has your address in it. Anyone who has it can use your phone. | Trong lệnh có địa chỉ của máy. Ai có nó cũng dùng được điện thoại của bạn. |  |
| `guide.command.run` | Run it in the terminal on your computer | Chạy lệnh trong terminal trên máy tính |  |
| `guide.command.run.body` | Use Share to get it there. | Bấm Chia sẻ để gửi lệnh sang đó. |  |
| `guide.claudecode.note` | Claude Code asks before it uses a tool for the first time. The command saves the address as plain text in its settings on that computer. | Claude Code hỏi bạn trước khi dùng mỗi công cụ lần đầu. Lệnh này lưu địa chỉ dạng chữ thường trong cài đặt của nó trên máy tính đó. |  |
| `guide.codex.note` | Codex asks before each step that changes something. The command saves the address as plain text in its settings on that computer. | Codex hỏi bạn trước mỗi bước làm thay đổi gì đó. Lệnh này lưu địa chỉ dạng chữ thường trong cài đặt của nó trên máy tính đó. |  |
| `guide.other.1` | Find custom MCP servers or connectors in its settings. | Tìm mục MCP server hoặc connector riêng trong cài đặt của AI đó. |  |
| `guide.other.2` | Paste the address. If it asks about a sign-in, choose none. | Dán địa chỉ. Nếu hỏi cách đăng nhập thì chọn không đăng nhập. |  |
| `guide.other.note` | It has to take a remote MCP server (Streamable HTTP) without a sign-in. Many AI apps don’t. | AI đó phải nhận MCP server từ xa (Streamable HTTP) không cần đăng nhập. Nhiều app AI chưa nhận. |  |
| `guide.go` | Copy it, open {ai} | Sao chép và mở {ai} | Opens the page where that AI takes the address. ChatGPT, Claude, Gemini: one button for both, in step 1 |
| `guide.chatgpt.1` | Choose Add, then Add custom MCP server. | Chọn Add, rồi Add custom MCP server. | Button names stay in English: that’s what the page shows |
| `guide.chatgpt.2` | Give it a name and paste the address into Server URL. For Authentication, choose No authentication. | Đặt tên, dán địa chỉ vào ô Server URL. Authentication chọn No authentication. |  |
| `guide.chatgpt.3` | Tick I understand, then choose Create as a plugin, then Connect. | Đánh dấu ô I understand, bấm Create as a plugin, rồi Connect. |  |
| `guide.chatgpt.note` | If you don’t see Add custom MCP server, your account can’t use it yet: OpenAI promises it only for Business, Enterprise and Edu. For voice, go to Settings › Plugins in ChatGPT, choose this plugin and set Permission to Allow all tools. In a voice chat, ChatGPT can’t ask you about each step. | Không thấy Add custom MCP server thì tài khoản của bạn chưa dùng được: OpenAI chỉ hứa cho gói Business, Enterprise và Edu. Muốn điều khiển bằng giọng nói thì vào Settings, Plugins trong ChatGPT, chọn plugin này, đổi Permission thành Allow all tools. Khi đang nói chuyện, ChatGPT không hỏi được từng bước. |  |
| `guide.claude.1` | Choose + Add, then Add custom connector. | Chọn + Add, rồi Add custom connector. |  |
| `guide.claude.2` | Paste the address and choose Continue. For Sign-in method, choose No sign-in, then Add. | Dán địa chỉ, bấm Continue. Sign-in method chọn No sign-in, rồi Add. |  |
| `guide.claude.note` | We haven’t tried this one yet. Claude’s help page says it works on every plan. Free takes one custom connector; on Team and Enterprise an owner has to add it. | Chúng tôi chưa thử cách này. Trang trợ giúp của Claude nói gói nào cũng dùng được. Gói Free chỉ thêm được một connector; gói Team và Enterprise phải do chủ nhóm thêm. |  |
| `guide.gemini.1` | Go to Settings › Connected Apps. If it isn’t there, look under Personal Intelligence. | Vào Settings, Connected Apps. Nếu không thấy, tìm trong Personal Intelligence. |  |
| `guide.gemini.2` | Under Custom apps, paste the address into the link field. No field? Choose Add a custom app first. Then choose Next and follow the steps. | Ở mục Custom apps, dán địa chỉ vào ô nhập link. Nếu không thấy ô này, chọn Add a custom app trước. Sau đó bấm Next rồi làm theo các bước. |  |
| `guide.gemini.3` | In a chat, type @ and choose the PhoneConnector app. | Khi chat, gõ @ rồi chọn app PhoneConnector. |  |
| `guide.gemini.note` | We haven’t tried this one yet, and it may refuse an address without a sign-in. Google offers it only in the USA, in English, from age 18, with a personal account. Gemini asks you before every action that changes something. | Chúng tôi chưa thử cách này, và Gemini có thể không nhận địa chỉ không cần đăng nhập. Google chỉ mở ở Mỹ, bằng tiếng Anh, từ 18 tuổi, với tài khoản cá nhân. Gemini hỏi bạn trước mỗi thao tác làm thay đổi gì đó. |  |

### Test (both). Onboarding step and its own page

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `test.title` | Test | Kiểm tra |  |
| `ob.test.title` | See it work | Xem nó chạy thử |  |
| `test.body` | The app calls its own address, as ChatGPT would, and presses this button for you. | App gọi vào địa chỉ MCP của chính nó, giống như ChatGPT sẽ gọi, rồi bấm ô này thay bạn. |  |
| `test.target` | Button for the AI to press | Ô để AI bấm thử | The test looks for exactly these words on the screen: keep them unique, and unchanged until the round ends |
| `test.pressed` | The AI pressed it | AI bấm được rồi |  |
| `test.leg.vpn` | VPN | VPN | iOS only |
| `test.leg.access` | Accessibility service | Dịch vụ trợ năng | Android only |
| `test.leg.relay` | Relay | Máy chủ trung gian |  |
| `test.leg.phone` | iPhone’s control service | Phần điều khiển của iPhone | iOS only |
| `test.leg.press` | Read the screen and tap | Đọc màn hình và bấm |  |
| `test.running` | Testing | Đang kiểm tra |  |
| `test.passed` | Everything works | Mọi chặng đều chạy |  |
| `test.failed` | One part isn’t working | Có một chặng chưa chạy |  |
| `test.vpnSilent` | The VPN didn’t answer. | VPN chưa trả lời. |  |
| `test.missed` | It tapped, but missed the button above. | Đã bấm nhưng không trúng ô ở trên. |  |
| `test.blocked` | The parts above have to work first. | Các chặng trên phải chạy trước. |  |
| `test.oddAnswer` | The relay sent an answer the app doesn’t understand. | Máy chủ trung gian trả lời lạ. |  |
| `test.why` | Test | Kiểm tra | Sent as `why`; shows up in History |

### Onboarding · The first request (both)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.try.title` | Now ask {ai} | Giờ thử nhờ {ai} | For another AI: ob.try.title.other |
| `ob.try.title.other` | Now ask your AI | Giờ thử nhờ AI của bạn |  |
| `ob.try.body` | Send this in a new chat. This page notices when it works. | Gửi câu này trong một cuộc chat mới. AI gọi được vào máy là trang này biết ngay. |  |
| `ob.try.body.computer` | Send this in {ai} on your computer. This page notices when it works. | Gửi câu này trong {ai} trên máy tính. AI gọi được vào máy là trang này biết ngay. | Claude Code, Codex |
| `ob.try.prompt` | Use PhoneConnector to open Maps and find a café near me. | Dùng PhoneConnector mở Bản đồ và tìm quán cà phê gần tôi. |  |
| `ob.try.go` | Copy it, open {ai} | Sao chép và mở {ai} | ChatGPT, Claude, Gemini. The others: ob.try.copy |
| `ob.try.copy` | Copy the request | Sao chép câu này |  |
| `ob.try.waiting` | Waiting for its first command | Đang chờ lệnh đầu tiên từ AI |  |
| `ob.try.help` | Nothing happens? | Không thấy gì? |  |
| `ob.try.help.at` | Type @ in the chat and choose the name you gave it. | Gõ @ trong khung chat rồi chọn tên bạn đã đặt. | ChatGPT, Gemini |
| `ob.try.help.plus` | In the chat, choose + › Connectors and turn it on. | Trong khung chat, bấm + › Connectors rồi bật nó lên. | Claude |
| `ob.try.help.command` | Check that the command ended without an error, then start {ai} again. | Xem lệnh lúc nãy có báo lỗi không, rồi mở lại {ai}. | Claude Code, Codex |
| `ob.try.help.other` | Check that it is turned on for this chat. | Xem nó đã được bật trong cuộc chat này chưa. | Another AI |
| `ob.try.help.ios` | Keep iPhone unlocked, and don’t swipe PhoneConnector closed. | Để iPhone mở khoá, và đừng vuốt đóng PhoneConnector. |  |
| `ob.try.help.android` | Keep the phone unlocked, and Allow control on. | Để điện thoại mở khoá, và bật Cho phép điều khiển. |  |
| `ob.try.help.again` | Still nothing? Go back and add the address once more. | Vẫn không được thì quay lại, thêm địa chỉ một lần nữa. |  |
| `ob.try.done` | It works | Chạy được rồi |  |
| `ob.try.done.body` | {ai} just did this on your phone: | {ai} vừa làm việc này trên máy bạn: | {ai}: the name in the history. Below it the calls so far, the latest three |

### Voice (iOS). Optional onboarding step and its own page

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `voice.title` | Start it with your voice | Gọi AI bằng giọng nói |  |
| `voice.body` | Opens ChatGPT Voice, says hello so it answers right away, then goes back to the Home Screen. Speak when you hear it. | Mở ChatGPT Voice, chào để nó trả lời ngay, rồi về màn hình chính. Nghe nó trả lời là bạn nói được. |  |
| `voice.siri` | Siri | Siri |  |
| `voice.siri.say` | “Siri, AI” | “Siri, AI” | English also “Start AI”, “Talk to AI”; Vietnamese also “Bật AI”, “Nói chuyện với AI” |
| `voice.siri.body` | Works now, nothing to set up. To say “Siri” instead of “Hey Siri”: Settings › Siri › Requests. | Dùng được ngay. Muốn gọi “Siri” thay cho “Hey Siri”: Cài đặt › Siri › Requests. |  |
| `voice.siri.cost` | No extra battery use | Không tốn thêm pin |  |
| `voice.back` | Back Tap | Back Tap | Apple’s name in both languages |
| `voice.back.body` | Tap the back of the iPhone twice. Settings › Accessibility › Touch › Back Tap. | Gõ 2 lần vào lưng máy. Cài đặt › Trợ năng › Touch › Back Tap. |  |
| `voice.back.cost` | Reads the motion sensor while the screen is on | Đọc cảm biến chuyển động suốt lúc màn hình sáng |  |
| `voice.vocal` | Vocal Shortcuts | Vocal Shortcuts |  |
| `voice.vocal.body` | Your own phrase, without saying Siri. Settings › Accessibility › Vocal Shortcuts. | Câu gọi riêng, không cần gọi Siri. Cài đặt › Trợ năng › Vocal Shortcuts. |  |
| `voice.vocal.cost` | Keeps the microphone on all the time (orange dot) | Giữ micro mở suốt (chấm cam) |  |
| `voice.measured` | Back Tap and Vocal Shortcuts belong to iOS and run even when PhoneConnector is closed. Measured on an iPhone 14 Plus, they took 10–13% of the processor, so the phone gets warm. | Back Tap và Vocal Shortcuts là của iOS, chạy cả khi PhoneConnector đã đóng. Đo trên iPhone 14 Plus: tốn 10–13% CPU nên máy ấm lên. |  |
| `voice.shortcut` | Both need a shortcut first | Cả hai cần tạo phím tắt trước |  |
| `voice.shortcut.body` | In the Shortcuts app, create a shortcut with PhoneConnector’s action “Talk to AI”. Then choose it in Back Tap or Vocal Shortcuts. | Trong app Phím tắt, tạo một phím tắt với hành động “Nói chuyện với AI” của PhoneConnector. Rồi chọn nó ở Back Tap hoặc Vocal Shortcuts. |  |
| `voice.shortcut.open` | Open Shortcuts | Mở Phím tắt |  |
| `voice.needs` | For voice you need | Muốn dùng giọng nói thì cần |  |
| `voice.needs.1` | The ChatGPT app, signed in to the account that has this plugin | App ChatGPT đăng nhập đúng tài khoản có plugin này |  |
| `voice.needs.2` | The plugin’s Permission set to Allow all tools | Quyền của plugin là Allow all tools |  |
| `voice.needs.3` | An unlocked phone | Điện thoại đang mở khoá |  |
| `voice.idle` | Started this way without opening the app, everything turns off after 15 minutes without a command. | Gọi bằng các cách này mà không mở app thì sau 15 phút không có lệnh nào, mọi thứ tự tắt. |  |

### Onboarding · It works (both). The last page

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.done.keep.ios` | Leave PhoneConnector in the background. If you swipe it closed, everything stops, including the VPN. | Cứ để PhoneConnector chạy nền. Vuốt đóng app là tắt hết, kể cả VPN. |  |
| `ob.done.keep.android` | It keeps working while you use other apps. | Sang app khác vẫn chạy. |  |
| `ob.done.stop` | To stop it at any time, turn off Allow control. | Muốn dừng lúc nào cũng được: tắt Cho phép điều khiển. |  |
| `ob.done.restart.ios` | After a restart, open PhoneConnector once. | Khởi động lại máy thì mở PhoneConnector một lần. |  |
| `ob.done.home` | Go to PhoneConnector | Vào PhoneConnector |  |

### Onboarding · Android only

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `a.access.title` | Turn on accessibility | Bật trợ năng |  |
| `a.access.body` | Android lets an app read the screen and tap only through this service. | Android chỉ cho app đọc màn hình và bấm qua dịch vụ này. |  |
| `a.access.s1` | Open Accessibility settings | Mở cài đặt Trợ năng |  |
| `a.access.s2` | Choose PhoneConnector | Chọn PhoneConnector | On some phones under “Installed apps” or “Downloaded apps” |
| `a.access.s2.body` | Under Downloaded apps, on some phones Installed apps. | Trong mục Ứng dụng đã tải xuống, một số máy ghi là Ứng dụng đã cài. |  |
| `a.access.s3` | Turn it on, then choose Allow | Bật lên, rồi chọn Cho phép |  |
| `a.access.drawn` | Use PhoneConnector | Sử dụng tính năng PhoneConnector | The drawn switch in step 3 |
| `a.access.dialog` | Allow PhoneConnector to have full control of your device? | Cho phép PhoneConnector toàn quyền kiểm soát thiết bị của bạn? | Android’s own words, checked on Android 15. Its three buttons stand one below the other |
| `a.allow` | Allow | Cho phép | Android’s own buttons |
| `a.deny` | Deny | Từ chối |  |
| `a.uninstall` | Uninstall | Gỡ cài đặt | Android’s third button in that question |
| `a.access.back` | PhoneConnector opens again by itself. | PhoneConnector sẽ tự mở lại. | Below the steps |
| `a.access.go` | Open Accessibility | Mở Trợ năng |  |
| `a.access.on` | Accessibility is on | Trợ năng đã bật |  |
| `a.restricted.first` | Android will refuse the first time and show a warning. Close it and come back here: this page shows the way. | Lần đầu Android sẽ chặn và hiện cảnh báo. Đóng lại rồi quay về đây, trang này chỉ cách mở. | Only if the app can read from Android that it is restricted |
| `a.restricted.title` | Still off? Android may block it | Vẫn chưa bật được? Có thể Android đang chặn | Android 13 or later. Shown once the owner came back and the service is still off |
| `a.restricted.body` | Android blocks this at first for apps from outside Google Play. Open App info, tap ⋮ at the top, choose Allow restricted settings, then try again. | App cài ngoài Google Play thì lúc đầu Android chặn. Mở Thông tin ứng dụng, bấm ⋮ ở góc trên, chọn “Cho phép các chế độ cài đặt bị hạn chế”, rồi thử lại. | Don’t quote the title of Android’s warning: it differs between versions |
| `a.restricted.go` | Open App info | Mở Thông tin ứng dụng |  |
| `a.restricted.drawn` | Allow restricted settings | Cho phép các chế độ cài đặt bị hạn chế | In the drawn ⋮ menu |
| `a.battery.title` | Let it run in the background | Cho chạy nền khi tắt màn hình |  |
| `a.battery.body` | Otherwise Android may cut the connection to save battery, and your AI can’t reach the phone. | Không thì Android có thể ngắt kết nối để tiết kiệm pin, và AI không gọi vào máy được. |  |
| `a.battery.next` | Android asks once. Choose Allow. | Android hỏi một lần. Chọn Cho phép. | Above the drawn question |
| `a.battery.dialog` | Let app always run in background? | Cho phép ứng dụng luôn chạy trong nền? | Android’s own words |
| `a.battery.go` | Allow background use | Cho phép chạy nền |  |
| `a.battery.on` | Background use is allowed | Chạy nền: đã bật |  |
| `a.battery.skip` | Not now | Để sau |  |
| `a.battery.maker` | Some phone makers add limits of their own. If it still disconnects, see dontkillmyapp.com. | Một số hãng máy chặn thêm. Nếu vẫn bị ngắt, xem dontkillmyapp.com. |  |
| `a.service.about` | Lets the AI you connect see your screen and use this phone for you. Turn it off here or in the app to stop at once. | Cho phép AI của bạn xem màn hình và thao tác thay bạn. Tắt công tắc trong app để dừng ngay. | android:description of the service |

### Home

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `home.live.ios` | Your AI can use this iPhone | AI dùng được iPhone này | Both switches on, all ready |
| `home.live.android` | Your AI can use this phone | AI dùng được máy này | Both switches on, all ready |
| `home.live.ai` | {ai} is using this phone | {ai} đang dùng máy này | Android, while a command runs |
| `home.paused` | Control is off | Đang tắt điều khiển |  |
| `home.closed` | AIs can’t call in | AI chưa gọi vào được | MCP off, control ready |
| `home.starting` | Starting | Đang bật |  |
| `home.offline` | Waiting for a connection | Đang chờ có mạng |  |
| `home.relay` | Connecting to the relay | Đang nối máy chủ trung gian |  |
| `home.action` | Needs your help | Cần bạn xử lý | Something only the owner can fix |
| `home.control` | Allow control | Cho phép điều khiển | The first switch |
| `home.mcp` | MCP on | Bật MCP | The second switch |
| `home.node.phone.ios` | This iPhone | iPhone này | The end of the line |
| `home.node.phone.android` | This phone | Máy này |  |
| `home.node.ai` | Your AI | AI của bạn | The other end of the line |
| `home.address` | Your address | Địa chỉ của bạn |  |
| `home.address.copy` | Copy address | Sao chép địa chỉ |  |
| `home.address.share` | Send to another of your devices | Gửi sang máy khác của bạn |  |
| `home.address.warn` | Anyone who has this address can use your phone. Don’t post it or send it to anyone. | Ai có địa chỉ này cũng dùng được điện thoại của bạn. Đừng đăng lên đâu hoặc gửi cho người khác. |  |
| `home.guide` | Add to your AI | Thêm vào AI của bạn |  |
| `home.test` | Test the connection | Kiểm tra kết nối |  |
| `home.talk` | Talk to AI | Nói chuyện với AI |  |
| `home.talk.body` | Opens ChatGPT Voice, then goes back to the home screen. | Mở ChatGPT Voice rồi về màn hình chính. |  |
| `home.talk.setup` | Set up Siri, Back Tap and more | Cài Siri, Back Tap và cách khác | iOS |
| `home.finish` | Finish setting up | Làm nốt phần cài đặt | Card while onboarding was left before Connect or Test |
| `home.finish.body` | Next: {step} | Tiếp theo: {step} |  |
| `home.finish.test` | check this phone | kiểm tra máy | home.finish.*: {step} of home.finish.body |
| `home.finish.connect` | connect your AI | nối với AI |  |
| `home.finish.try` | make the first request | nhờ AI việc đầu tiên |  |
| `home.recent` | History | Lịch sử |  |
| `home.recent.empty` | Each conversation in which an AI uses this phone shows up here. | Mỗi cuộc trò chuyện với AI có dùng máy này sẽ hiện ở đây. |  |
| `home.recent.all` | See all ({n}) | Xem tất cả ({n}) |  |
| `home.settings` | Settings | Cài đặt | Label of the gear |

### States of “Allow control”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `control.off` | Off | Đang tắt |  |
| `control.off.body` | Nothing on this phone can be read or tapped. | Không đọc hay bấm được gì trên máy này. |  |
| `control.problem` | Not running | Chưa chạy được | + the reason, + Try again |
| `control.loading` | Loading Apple’s control package | Đang nạp gói điều khiển của Apple | iOS |
| `control.loading.body` | About 20 MB, only once. | Khoảng 20 MB, chỉ cần một lần. | iOS |
| `control.starting` | Starting | Đang bật |  |
| `control.asking` | If iPhone asks to add a VPN configuration, choose Allow. This VPN only leads the phone back to itself. | iPhone hỏi thêm cấu hình VPN thì chọn Cho phép. VPN này chỉ dẫn điện thoại về chính nó. | iOS |
| `control.ready` | Ready | Sẵn sàng |  |
| `control.ready.body.ios` | Keeps working in other apps. Closing this app turns everything off, including the VPN. | Sang app khác vẫn chạy. Đóng hẳn app này là tắt hết, kể cả VPN. |  |
| `control.ready.body.android` | Keeps working while you use other apps. | Sang app khác vẫn chạy. |  |
| `control.airplane` | Control is open | Đã mở được phần điều khiển | iOS: ready, no network |
| `control.airplane.body` | Now turn off Airplane Mode, or reconnect, and you’re set. | Giờ tắt Chế độ máy bay, hoặc nối mạng lại, là dùng được. |  |
| `control.wifi` | Needs Wi-Fi once | Cần Wi-Fi một lần | iOS, mobile-data |
| `control.pairAgain` | Needs pairing again | Cần ghép đôi lại | iOS, pairing-rejected. Button: Pair again |
| `control.unreachable` | Can’t control the phone yet | Chưa điều khiển được | + the reason, + Try again |
| `control.access` | Accessibility is off | Chưa bật trợ năng | Android. Button: Open Accessibility |
| `control.access.body` | Without it, no AI can see or tap anything. | Chưa bật thì AI không xem hay bấm được gì. |  |
| `control.battery` | Android may stop it in the background | Android có thể tự tắt app khi chạy nền | Android, note under Ready. Button: Allow background use |

### States of “MCP on”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `mcp.off` | Closed | Đang tắt |  |
| `mcp.off.body` | AIs can’t call in. ChatGPT keeps its link to this address, so it works again as soon as you turn this on, on mobile data too. | AI không gọi vào được. ChatGPT vẫn giữ kết nối với địa chỉ này, bật lại là dùng được ngay, kể cả khi đang dùng 4G. |  |
| `mcp.waitControl` | Waiting for Allow control above | Đang chờ phần điều khiển ở trên |  |
| `mcp.waitNetwork` | Waiting for a network | Đang chờ có mạng |  |
| `mcp.connecting` | Connecting to the relay | Đang nối máy chủ trung gian | A reason from the core goes in the detail line |
| `mcp.on` | Open | Đang bật | Not “On”: next to “MCP on” that reads wrong when it is off |
| `mcp.on.body` | An AI that has this address can call in, also while you use other apps. | AI có địa chỉ này gọi vào được, kể cả khi bạn đang ở app khác. |  |

### Why it doesn’t work (Words.explain)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `why.unpaired` | Open PhoneConnector and pair first. | Mở PhoneConnector rồi ghép đôi trước. | unpaired; Siri says it too |
| `why.stopped` | Pairing didn’t finish. Tap Start pairing to try again. | Chưa ghép đôi xong. Bấm Ghép đôi để làm lại. | stopped; also after 4 minutes |
| `why.no-wifi` | Pairing needs Wi-Fi. Connect to Wi-Fi and try again. | Ghép đôi cần Wi-Fi. Nối Wi-Fi rồi thử lại. | no-wifi |
| `why.local-network` | PhoneConnector isn’t allowed on your local network. Open Settings › Apps › PhoneConnector, turn on Local Network, then try again. | iPhone chưa cho PhoneConnector dùng Mạng cục bộ. Mở Cài đặt › Ứng dụng › PhoneConnector, bật Mạng cục bộ rồi thử lại. | local-network |
| `why.vpn-refused` | PhoneConnector needs to add a VPN configuration. Tap Try again, then choose Allow. This VPN only leads the phone back to itself; your other apps’ traffic doesn’t go through it. | PhoneConnector cần thêm một cấu hình VPN. Bấm Thử lại rồi chọn Cho phép. VPN này chỉ dẫn điện thoại về chính nó, mạng của các app khác không đi qua đây. | vpn-refused |
| `why.vpn` | The VPN didn’t start. iPhone runs one VPN at a time: if you use another one, turn it off first. | Chưa bật được VPN. iPhone chỉ chạy một VPN mỗi lúc: nếu đang dùng VPN khác thì tắt nó trước. | vpn, tunnel-off |
| `why.pairing-rejected` | iPhone no longer accepts the earlier pairing. | iPhone không nhận lần ghép đôi trước nữa. | pairing-rejected |
| `why.mobile-data` | Mobile data works, but starting up needs Wi-Fi. Connect to Wi-Fi and come back here. No Wi-Fi around? Turn on Airplane Mode, wait until it says control is open, then turn it off. No need to pair again. | Dùng 4G vẫn được, chỉ lúc mới bật là cần Wi-Fi. Nối Wi-Fi rồi quay lại đây là chạy. Đang ở ngoài thì bật Chế độ máy bay, đợi ở đây báo mở được rồi tắt. Không cần ghép đôi lại. | mobile-data |
| `why.pairing-service-not-found` | iPhone hasn’t opened its control service. Tap Try again. If that doesn’t help, restart the iPhone. No need to pair again. | iPhone chưa mở phần điều khiển. Bấm Thử lại. Vẫn vậy thì khởi động lại iPhone, không cần ghép đôi lại. | pairing-service-not-found |
| `why.restart-needed` | iPhone still holds an older control package. Restart it, then open this app. | iPhone còn giữ gói điều khiển cũ. Khởi động lại iPhone rồi mở app này. | restart-needed |
| `why.download` | Couldn’t download Apple’s control package. Check your connection and try again. | Chưa tải được gói điều khiển của Apple. Kiểm tra mạng rồi thử lại. | download |

### History

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `history.title` | History | Lịch sử |  |
| `history.deleteAll` | Delete all | Xoá hết |  |
| `history.deleteAll.ask` | Delete all history? | Xoá hết lịch sử? |  |
| `history.deleteAll.body` | {n} conversations and every screenshot in them will be gone for good.<br>One: {n} conversation and every screenshot in it will be gone for good. | {n} cuộc trò chuyện và mọi ảnh màn hình trong đó sẽ mất hẳn, không lấy lại được. |  |
| `history.calls` | {n} calls<br>One: {n} call | {n} lần gọi |  |
| `history.failed` | {n} failed | {n} lần lỗi |  |
| `history.empty.title` | Nothing yet | Chưa có gì |  |
| `history.onPhone` | Kept only on this phone. Screenshots take up to 500 MB; the oldest go first. | Chỉ lưu trên máy này. Ảnh giữ tối đa 500 MB, ảnh cũ xoá trước. |  |
| `call.at` | At | Lúc |  |
| `call.took` | Took | Mất |  |
| `call.seconds` | {n} s | {n} giây |  |
| `call.why` | What for | Để làm gì |  |
| `call.picture` | Screenshot | Ảnh |  |
| `call.picture.share` | Share screenshot | Chia sẻ ảnh |  |
| `call.picture.gone` | This older screenshot was deleted to make room for new ones. | Ảnh cũ đã xoá để có chỗ cho ảnh mới. |  |
| `call.sent` | The AI called {tool} | AI gọi {tool} |  |
| `call.returned` | Returned | Trả về |  |
| `call.returnedError` | Returned (error) | Trả về (lỗi) |  |

### What a call did (titles in History; the core writes them)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `did.read` | Read the screen | Đọc màn hình |  |
| `did.screenshot` | Took a screenshot | Chụp màn hình |  |
| `did.waitChange` | Waited for the screen to change | Chờ màn hình đổi |  |
| `did.waitText` | Waited for “{text}” | Chờ chữ “{text}” |  |
| `did.waitGone` | Waited for “{text}” to go | Chờ hết chữ “{text}” |  |
| `did.apps` | Looked at the list of apps | Xem danh sách app |  |
| `did.open` | Opened {app} | Mở {app} |  |
| `did.openPage` | Opened {host} | Mở trang {host} |  |
| `did.close` | Closed {app} | Đóng {app} |  |
| `did.type` | Typed “{text}” | Gõ “{text}” |  |
| `did.clipRead` | Read the clipboard | Đọc bộ nhớ tạm |  |
| `did.clipCopy` | Copied “{text}” | Chép “{text}” |  |
| `did.tap` | Tapped | Chạm |  |
| `did.tapOn` | Tapped “{name}” | Chạm “{name}” | If the core gives the name |
| `did.doubleTap` | Double-tapped | Chạm hai lần |  |
| `did.hold` | Touched and held | Chạm và giữ |  |
| `did.swipe` | Swiped | Vuốt |  |
| `did.drag` | Dragged | Kéo |  |
| `did.scroll` | Scrolled | Cuộn | × {n} when more than once |
| `did.zoomIn` | Zoomed in | Phóng to |  |
| `did.zoomOut` | Zoomed out | Thu nhỏ |  |
| `did.back` | Went back | Quay lại |  |
| `did.home` | Went to the Home Screen | Về màn hình chính |  |
| `did.recents` | Opened the app switcher | Xem các app đang mở |  |
| `did.notifications` | Opened notifications | Mở thông báo |  |
| `did.controlCenter` | Opened Control Center | Mở Trung tâm điều khiển |  |
| `did.controlCenter.android` | Opened Quick Settings | Mở Cài đặt nhanh |  |
| `did.volumeUp` | Volume up | Tăng âm lượng |  |
| `did.volumeDown` | Volume down | Giảm âm lượng |  |
| `did.lock` | Locked the phone | Khoá màn hình |  |
| `did.talk` | Greeted ChatGPT Voice and left it in the background | Chào ChatGPT Voice rồi để nó chạy nền |  |
| `did.talk.android` | Opened ChatGPT Voice and left it in the background | Mở ChatGPT Voice rồi để nó chạy nền | Android opens Voice, waits until it listens and goes Home. It sends no greeting |

### Settings

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `settings.title` | Settings | Cài đặt |  |
| `settings.connection` | Connection | Kết nối |  |
| `settings.changeAddress` | Change address | Đổi địa chỉ |  |
| `settings.changeAddress.ask` | Change the address? | Đổi địa chỉ? |  |
| `settings.changeAddress.body` | The old address stops working at once. You’ll need to add the new one to each AI you use. | Địa chỉ cũ ngừng dùng được ngay. Bạn cần thêm địa chỉ mới vào từng AI đang dùng. |  |
| `settings.pairAgain` | Pair again | Ghép đôi lại | iOS |
| `settings.setup` | Setup guide | Xem lại hướng dẫn cài đặt |  |
| `settings.general` | General | Chung |  |
| `settings.voice` | Voice | Giọng nói |  |
| `settings.language` | Language | Ngôn ngữ |  |
| `settings.language.value` | English | Tiếng Việt |  |
| `settings.access` | Accessibility | Trợ năng | Android. Value: On / Off |
| `settings.battery` | Background use | Chạy nền | Android. Value: Allowed / Not allowed |
| `settings.on` | On | Đang bật |  |
| `settings.off` | Off | Đang tắt |  |
| `settings.allowed` | Allowed | Đã cho phép |  |
| `settings.notAllowed` | Not allowed | Chưa cho phép |  |
| `settings.about` | About | Giới thiệu |  |
| `settings.github` | Source code on GitHub | Mã nguồn trên GitHub |  |
| `settings.licences` | Licences | Giấy phép |  |
| `settings.privacy` | Where your data goes | Dữ liệu của bạn đi đâu |  |
| `settings.privacy.screen` | What’s on the screen goes to the AI that asked for it, through the relay {host}. The relay passes it on and stores none of it. | Nội dung màn hình đi tới AI đã gọi, qua máy chủ {host}. Máy chủ này chỉ chuyển tiếp, không lưu lại. |  |
| `settings.privacy.history` | History and screenshots stay on this phone. | Lịch sử và ảnh màn hình chỉ nằm trên máy này. |  |
| `settings.privacy.relay` | The relay keeps hashed keys, to check that an address is yours, and whether the phone is switched off. | Máy chủ chỉ giữ khoá đã băm, để biết địa chỉ có đúng là của bạn, và máy đang bật hay tắt. |  |
| `settings.version` | Version | Phiên bản |  |

### Talk to AI

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `talk.title` | Talk to AI | Nói chuyện với AI | App Intent title. Never write “iPhone” in the description: Apple refuses it |
| `talk.about` | Lets the AI control this device, opens ChatGPT Voice, says hello so it answers right away, then leaves it in the background. | Cho AI điều khiển máy này, mở ChatGPT Voice, chào để nó trả lời ngay, rồi để nó chạy nền. |  |
| `talk.starting` | Opening ChatGPT Voice | Đang mở ChatGPT Voice |  |
| `talk.listening` | ChatGPT is listening. You can speak now. | ChatGPT đang nghe. Bạn nói được rồi. | Android toast |
| `talk.failed` | ChatGPT Voice didn’t start. Have a look at ChatGPT’s screen. | ChatGPT chưa bật được Voice. Xem màn hình ChatGPT. | Android toast |
| `talk.missing` | ChatGPT isn’t installed on this phone. | Chưa cài ChatGPT trên máy này. | Android toast |
| `talk.needAccess` | Turn on accessibility first. | Bật trợ năng trước đã. | Android toast |
| `talk.assistant` | Make it your phone’s assistant | Dùng làm trợ lý của máy | Android, ONLY if the assistant role works |
| `talk.assistant.body` | Then the assistant gesture (hold the power button, or swipe from a corner) starts Talk to AI. | Khi đó giữ nút nguồn hoặc vuốt từ góc màn hình là gọi AI. |  |
| `talk.stopBar` | {ai} is using this phone | {ai} đang dùng máy này | Android Stop bar, on top of other apps |
| `talk.stop` | Stop | Dừng |  |

### Strings the system shows

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `sys.localNetwork` | Lets this iPhone pair with itself, so the AI you choose can control it. | Để iPhone này ghép đôi với chính nó, nhờ vậy AI bạn chọn mới điều khiển được. | NSLocalNetworkUsageDescription |
| `sys.vpnServer` | This iPhone | iPhone này | NETunnelProviderProtocol.serverAddress |
| `sys.siri1` | AI | AI | App Shortcuts, as today |
| `sys.siri2` | Start AI | Bật AI |  |
| `sys.siri3` | Talk to AI | Nói chuyện với AI |  |

### Android system pieces

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `a.notification.on` | An AI can use this phone | AI dùng được máy này | Only if a foreground service needs a notification |
| `a.notification.channel` | Connection | Kết nối |  |
| `home.locked` | Unlock the phone so the AI can use it. | Mở khoá máy thì AI mới dùng được. |  |
<!-- /copy -->

## 16. Proposals

Not in the product today, and not drawn as if they were.

1. **Live download progress.** `DeveloperImage` fetches with `data(from:)`. With a delegate the 20 MB could show how far they are.
2. **Control Center button (iOS) and Quick Settings tile (Android)** for *Allow control*: the fastest way to stop. On iOS starting needs the app, stopping may not.
3. **Live Activity while an AI works (iOS)** with a Stop button, as Android's bar has.
4. **Ask before risky steps.** Today the relay only tells the AI to ask before it pays, sends or deletes. A question on the phone would make it certain.
5. **An address for each AI**, so that one can be cut off without setting up the others again.
6. **History in the language of the app.** The core writes what a call did as finished text. If it wrote the tool and its values only, the app could word it.
