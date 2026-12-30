# Unhand design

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

Unhand is not connected with Vercel. We use the font under its licence and follow the method. Our names and roles are our own.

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

### 8.6 The stage

The drawing of a setup page: a panel in `raised`, radius as a card, which takes all the room between the bar and the title. In it the *pieces*: what the owner will see outside of this app, one below the other in the order in which they come, each with a small number (22, `surface`, `ink2`) when there are several. Few pieces are drawn larger, many smaller (130% for one or two, 120% for three, 108% for four, 88% for five).

**What belongs to the system looks like the system, never like us.** A question, a sheet, a row or a switch of Settings, the search field, the edit menu with *Paste* (a bubble of its own next to the field), the passcode: the system's font, colours, shapes and words, in light and dark, in the language of the phone. On iOS that is SF, the alert with two capsules, the green switch, the panel with a red *Restart* at the left. On Android it is Material: the dialog with text buttons at the right, the list with a heading, the Material switch, the popup menu, the warning that is dark also in light mode. A switch is drawn the way the owner finds it: off. Build them from real pictures from the simulator and the emulator, not with these mockups (`.n-*` in `mockup.css` is as close as CSS gets).

**Ours in a drawing are the dot and a few words.** The dot: 24, `liveFill` at 30% with a 2 px ring, at the lower right of what to tap. The words (`detail`, `ink2`): where or when the pieces below them come (*In Settings*, *After the restart*, *On the page that opens*), and under the passcode dots whose code it is (`ob.code`), since bare dots read as a page counter. Nothing else.

The page of an AI is a website, not the system: its fields and buttons are drawn plainly (`surface`, radius 12, `detail`), in the words that page shows, never translated.

Hidden from VoiceOver / TalkBack as a whole, with one label that says the same in a sentence. The exception is *Getting ready*: its button is a real button that they can see, because the test finds it by reading the screen (section 10).

Below the stage: title in `display`, one line in `body`/`ink2`, then at most one closed question (`body`, `ink2`, medium, 44 high, chevron on iOS and the arrow down on Android; open it shows one to three sentences). Pinned at the bottom: the main button and at most one quiet one (8.1).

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

Over every app while an AI works, top centre, below the status bar: capsule 44 high in `ink` (`onInk` text, `detail` 500), live node, "ChatGPT is using this phone", and at the right a separate capsule in `failFill` with "Stop". The whole bar stops, not only the red part. It turns *Allow control* off, stays 30 s after the last command, and has `shadow.floating`. After the app's own test it goes away at once: no AI is there to stop.

## 9. Screens and states

> **Being rebuilt.** the owner approved a new structure for the iPhone app on 2026-12-31: four tabs (Control, History, AI, Settings), one thing to do per state, the language chosen in the app, a question on the phone when an AI signs in. The iOS app is built from that prototype; its words are in `copy.json` already (sections `tabs`, `ais` and the keys noted as iOS). Sections 8 to 10 and the mockups still show the app before it, and are brought in line next. Android follows later.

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
| `ready` | live | `control.ready` | none: what works needs no sentence | |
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
| relay `ready` | live | `mcp.on` | none |
| relay anything else | busy | `mcp.connecting` | the reason, if there is one |

### Others

| Screen | States |
|---|---|
| Test (`test-*`) | running, passed, failed (one leg red, later ones "The parts above have to work first."), missed the button. *Try again* disabled while running |
| Add to your AI (`guide`, `guide-*`) | first the list: ChatGPT, Claude, Claude Code, Codex, Gemini, Another AI. They are not equals, and the tag at the end of each row says so. Then the same page as step 4 of the setup (section 10), without *I've added it*. Facts from [`docs/clients.md`](../docs/clients.md) |
| Voice (`voice`) | one page, iOS. Android: *Make it your phone's assistant*, only if the role works |
| History (`history`, `history-empty`, `history-delete`) | list, swipe, ask before *Delete all*. Closes itself when the last one is gone |
| Conversation (`conversation`) | calls on the line, reloads every 2 s, *Share* gives `calls.jsonl` |
| Call (`call`, `call-error`, `call-gone`) | with screenshot, failed, screenshot deleted |
| Settings (`settings`) | new. Connection, Voice, Language, About |

*Language* opens the system's page for this app (iOS: `UIApplication.openSettingsURLString`; Android 13+: `ACTION_APP_LOCALE_SETTINGS`, below it hide the row). No language switch of our own.

## 10. Onboarding logic

For someone who has never heard of MCP. A page of the setup is **a drawing, a title, a button**:

- **Few words.** Outside the drawing a page has at most about 25 words: a title of up to 5 words, one line of up to 14, one button, at most one quiet second choice. What only some people need is closed behind a question (*Not a developer?*, *Can't find it?*, *Don't see this?*, *Nothing happens?*) or appears when it really goes wrong. No page that only explains.
- **The drawing does the explaining.** It takes the room that is left (8.6), and shows what the owner will see outside of this app, in the order in which it comes, with a dot on what to tap.
- **One moment, one group.** Pieces that come in another place or at another time stand under a few words of ours that say so (*In Settings*, *After the restart*). A question that iOS asks inside this app, before anything else, has a page of its own.
- **A reason where the system frightens.** Where iOS or Android warns (Developer Mode, the VPN, full control), the one line under the title answers that warning in plain words, and says that it can be turned off.
- **The fewest taps.** When the app sees that a step is finished, it goes on by itself. The button does the tedious part: it copies the word, then opens Settings.
- **Nothing counts as done before the app has seen it work.**
- **Each system goes its own way.** The two flows below share the end (which AI, first request) and nothing else: the steps, their order and what is drawn follow what that system really asks.

The numbered steps show at the top as a small line with 5 nodes; VoiceOver and TalkBack read `common.step` for it. No step number in the text.

### iOS

Welcome → **1 Developer Mode** (first the local network) → **2 Pair** → **3 VPN, then getting ready** → **4 Which AI, add it** → **5 First request**, which is also the end.

| Page | Drawing (numbered) | Words | Buttons | Goes on |
|---|---|---|---|---|
| Welcome `ob-welcome` | one request and the five things the AI did | `ob.welcome.*` | *Set it up* · quiet *Which AIs work?* (the list of 8.7, to read) | |
| 1 `ob-local` | iOS's question about the local network, with our sentence in it (`sys.localNetwork`) | `ob.local.*` | *Continue*: starts the offer to pair, which brings the question | allowed and the offer is up → `ob-dev`, or `ob-pair` if the switch is on |
| 1 `ob-dev` | *In Settings:* 1 the search, *Paste* · 2 the result · 3 the switch · 4 *Restart*, in its panel without the sentence · *After the restart:* 5 *Turn On*, passcode · *Then open Unhand again* | `ob.dev.*`, closed *Not a developer?* | *Open Settings* · quiet *It's already on* → step 2 | the restart closes the app; opened again, it is on step 2 |
| 1 waiting `ob-dev-waiting` | the same | no line; `ob.pair.waiting`, closed *Can't find it?* | the same | pairing arrives (it was on already) → 3 |
| 2 `ob-pair` | *In Settings:* 1 the search, *Paste* · 2 the result · 3 the row *Pair with Unhand* · 4 passcode | `ob.pair.*` | *Open Settings* | paired → 3 |
| 2 waiting `ob-pair-waiting` | the same | `ob.pair.waiting`, closed *Can't find it?* | *Open Settings* | |
| 2 `ob-pair-on` | the same | `ob.pair.on` | *Continue* | only when the owner goes back to it |
| 3 `ob-vpn` | 1 the VPN question with its second line · 2 passcode | `ob.vpn.*`, closed *Have another VPN?* | *Add the VPN* | allowed → getting ready. Left out if the configuration exists |
| 3 `ob-start`, `ob-test` | the button for the AI to press | title `ob.start.title`, one line that changes: `ob.start.vpn` → `.phone` → `.image` (only if the package is missing) → `.test` | none while it works · *Later* at the top | |
| 3 `ob-test-passed` | the button, pressed | `ob.start.ready.*` | *Continue* | |
| 4 `ob-connect` | none: the list of AIs (8.7) | `ob.connect.*` | a row | |
| 4 `ob-connect-<ai>` | *On the page that opens:* that AI's page, in its own words, with a dot where the address goes and on what has to be chosen; for Claude Code and Codex the command | `guide.*` | *Copy address, open ChatGPT* · quiet *Use my computer*. Once tapped: *I've added it* · quiet the first button again | an AI connects to the address while this page is open → 5 |
| 5 `ob-try-<ai>` | the sentence to send, and "Waiting for ChatGPT" | `ob.try.*`, closed *Nothing happens?* | *Copy, open ChatGPT* | a real call arrives → the end |
| End `ob-try-chatgpt-done` | who called and its latest three calls | `ob.try.done`, `ob.done.keep.ios` | *Done* → Home | |

- **The local network comes first, on its own page.** Apple shows the Developer Mode page only once pairing was started (or the iPhone was paired with a Mac before), and starting our offer makes iOS ask about the local network. So `ob-local` draws that question, and *Continue* starts the offer. It needs Wi-Fi: without it the button is off and `why.no-wifi` stands on top; it turns on by itself. The page shows until one offer of ours has been up: iOS has no way to tell whether the question was answered. After a reinstall it may be drawn although iOS doesn't ask again; then *Continue* just goes on.
- **Step 1 counts as done** when *Open Settings* was tapped with our offer up, not before. The offer stays up while the owner is in Settings.
- **Can the app see the switch?** It reads `security.mac.amfi.developer_mode_status`. On → `ob-dev` is left out. Off, or the read fails → it shows. That read is undocumented, so `ob-dev` always makes sense to someone who has it on: *It's already on*.
- **After the restart** the app is closed, and nothing can call the owner back: the drawing ends with *Then open Unhand again*. A cold start with "step 1 done" stored opens on step 2, unless the read says off.
- **The switch off and a row *Pair with* are never drawn together:** iOS builds that list only once the switch is on.
- **Paired by itself.** While step 1 waits, an owner whose switch was on may pair right there. The app then goes straight to step 3.
- **Back.** On step 1 it leads to Welcome and stops the offer. On `ob-pair` it leads to `ob-dev`, or to Welcome if that page was left out. While a page waits for Settings, the back arrow stays; there is no *Cancel*.
- **Getting ready** is one page for the first start and the test: turn on the VPN, reach the iPhone's control service, download Apple's control package if it is missing (about 20 MB, once; the app learns that it is missing only after it has reached the iPhone), then press the button on that same page through the app's own address. The owner taps nothing. **The button is a real one, not a drawing:** the test finds it by reading the screen through the system's accessibility, so VoiceOver must see it, and the words `test.target` must stay on the screen until the round ends.
- **Not shown unless needed:** iOS below 27 (on Welcome, `ob-welcome-old`, *Set it up* off), no Wi-Fi, a refused question, a VPN that didn't start. There is no page that checks things. The app can't see another VPN; it only knows that ours didn't start, and then says what helps most often (`why.vpn`).
- **Starting the VPN.** `Model.run()` turns the tunnel on by itself once there is a pairing. During onboarding hold that back until *Add the VPN* is tapped, so that iOS's question comes after our drawing of it.
- **Which answer iOS marks** (read from iOS 26.5): for the local network neither, for the VPN *Don't Allow*. Never draw *Allow* as the filled one. The dot is what marks it.
- **Left out of the drawings on purpose:** the text of *Turn On Developer Mode?*. The text of the question with *Restart* is cut after two lines.
- **Not seen yet, so drawn plainly:** the two questions about the local network and the VPN (the simulator shows neither; they follow the look of iOS's other questions, both answers grey), the search result in Settings, and the row *Pair with* on iOS 27.

### Android

Welcome → **1 Accessibility** → **2 Background** → **3 Getting ready** (the test) → **4 Which AI, add it** → **5 First request**, the end. From step 4 on the pages are the same as on iOS, with Android's bars and buttons.

| Page | Drawing (numbered) | Words | Buttons | Goes on |
|---|---|---|---|---|
| 1 `ob-access-first` | 1 the row Unhand under *Downloaded apps*, greyed, with *Controlled by Restricted Setting* · 2 Android's warning with *OK* | `a.restricted.first.*` | *Open Accessibility* | back, still off → `ob-access-blocked` |
| 1 `ob-access-blocked` | 1 ⋮ at the top of *App info* · 2 *Allow restricted settings* · 3 the unlock | `a.restricted.title`, `.body` | *Open App info* · quiet *It wasn't blocked* → `ob-access` | back from App info → `ob-access` |
| 1 `ob-access` | 1 the row, *Off* · 2 the switch *Use Unhand*, off · 3 the question about full control, *Allow* first of three | `a.access.*` | *Open Accessibility* | the service starts → the app comes to the front by itself, step 2 |
| 2 `ob-battery` | Android's question, *Allow* marked | `a.battery.*` | *Allow background use* · quiet *Not now* | allowed → 3 |
| 3 `ob-test` | the button for the AI to press | `ob.start.title`, `ob.start.test` | none · *Later* at the top | |
| 3 `ob-test-passed` | the button, pressed | `ob.start.ready.*` | *Continue* | |

- **Android may refuse an app that came as a file, once.** That is the usual way in for us, not an error: the owner tries, Android warns (*App was denied access* on Android 15, *Restricted setting* on 13 and 14), and only after that App info offers *Allow restricted settings*, behind the phone's unlock. No app can read whether it is restricted (Android 15 throws when asked). What it can read is how it was installed: `InstallSourceInfo.packageSource` (Android 13 and later) says *from a file*. That is a hint, not proof: on the emulator an install from Files was not refused. So: installed from a file and the service was never on → step 1 starts with `ob-access-first`, which says *may*. If Android doesn't refuse, the owner lands on the switch, turns it on, and the app goes on. Otherwise step 1 starts with `ob-access`, and `ob-access-blocked` comes whenever the owner returns and the service is still off. Below Android 13 nothing is blocked and neither page shows.
- **The way back.** *Open Accessibility* leads to the list of services: Android keeps the direct page for system apps. Settings opens inside our task, so one *back* returns to the app. When the service starts during setup, the app comes to the front by itself.
- **Android's back gesture** works on every page, also where no arrow is drawn: one step back, and on the last page the same as *Done*.
- **No chevrons.** Android's rows have none; a row is simply tappable. A closed question has the arrow that points down.
- **Opening an AI.** *Copy address, open ChatGPT* opens the browser, also when the AI's app is installed: the page that takes the address is a web page. For ChatGPT that page is `https://chatgpt.com/plugins`; the home page on a phone only offers the app. An installed app may take the link over, so each app opens it in a way that stays in the browser (iOS: the address ends in `#no_universal_links`). Seen at phone size in a desktop browser only (pictures in `.private/design/chatgpt-phone/`); on a real phone, and on Free and Plus accounts, nobody has tried it. *Copy, open ChatGPT* of the first request may open the app.
- **Android's Stop bar** lies over the top of the screen while an AI works. After the app's own test it goes away at once (8.11), so that the line of steps, the arrow and *Later* are free.
- **Not asked:** notifications. "Install unknown apps" and Play Protect come before the app opens; the website and the README cover them.

### Both

- **The phone first, then the AI.** The test needs no AI. With it done, whatever fails later is on the AI's side.
- **Goes on by itself** only forward and only once. When the owner went *back* to such a page, *Continue* stands there as its only button (`ob-pair-on`, `ob-access-on`, `ob-battery-on`).
- **Which AI.** A tap on a row opens the page for that one. The choice is stored: the first request, Voice and *Add to your AI* use it. They are not equals, and the tag at the end of each row says so (`ai.*`). Below the list: the chosen AI sees the screen, with a link to *Where your data goes*.
- **Add it.** For ChatGPT, Claude and Gemini one button copies the address and opens the page; the drawing starts on that page. *Use my computer* shares the address. Claude Code and Codex get a ready command: `claude mcp add --transport http --scope user phone <address>` and `codex mcp add phone --url <address>`; *Send to my computer* shares it. A command is as secret as the address: same clipboard rules, never in a log. What an account can't do stands behind *Don't see this?*.
- **An AI says hello.** A relay that knows `hello` tells the phone when an AI connects to its address (`relay/README.md`, "Protocol note: hello"; the app asks for it). One that arrives while the page of an AI is open moves the setup on to step 5; an earlier one doesn't count, because clients say hello again whenever they reconnect. It means *connected*, not *works*: step 5 keeps its back arrow, and *It works* still waits for a real call. It can be missed (an older relay, the phone offline at that second, an AI that says hello only when first used), so *I've added it* stays the main button. No sentence is built on the name in it: it is only what the client says about itself.
- **First request.** One sentence to send. The page waits for a call in the history that is not the app's own test, and then is the end. In onboarding any earlier call counts; when the guide is opened again, only one made since the page appeared. It looks when the app comes to the front and whenever `calls` goes up.
- **Resume.** Store the step reached (`setup` in `UserDefaults` / `SharedPreferences`), and open there. Facts beat the stored value: no pairing → Pair; accessibility off → Accessibility.
- **Who sees it.** A new install. If there is a pairing but no stored step (an update of the present app), treat it as done.
- **Leaving.** *Getting ready* and every page after it have *Later*, also when the start fails, so that a blocked download is no dead end. It leads to Home, where *Finish setting up* names the next step (`home.finish.*`). Before that the app can do nothing yet, so there is no way past.
- **Small screens.** iOS 27 runs down to 375 × 667 pt (iPhone SE), and 320 × 568 with Display Zoom. The drawing scales down to fit, to 80% at most of the size it has after the factor of 8.6. If the page still doesn't fit, title and line go **above** the drawing and the page scrolls under the pinned button: what scrolls away is the end of the drawing, never the title.

| Step | Can go wrong | Shown as |
|---|---|---|
| Local network, Pair | `no-wifi` | wait note on top, button off until Wi-Fi is there |
| Local network, Pair | `local-network` | fail note, *Open Settings* (the app's page) · quiet *Try again* |
| Pair | `stopped` (also after 4 min) | fail note, *Open Settings* starts again |
| Developer Mode, Pair | not found in Settings | *Can't find it?* as soon as it is waiting |
| VPN | `vpn-refused`, `vpn` | fail note, *Try again* |
| Getting ready | `download`, `restart-needed`, `pairing-service-not-found`, `mobile-data`, `pairing-rejected`, a leg of the test | note on top with the part and `why.*`, title `test.failed`, *Try again* or *Pair again* |
| Accessibility | refused by Android | see above |
| Background | refused | goes on with *Not now*; Home keeps the note |
| Add it | the AI's page has no such entry | *Don't see this?* |
| First request | nothing comes | *Nothing happens?*: how to pick it in this AI's chat, phone unlocked |

*Pair again* from Settings opens only step 2, and returns. *Setup guide* opens everything from Welcome, with a close button.

### Who builds what, and in which order

So that nothing is built twice: `design/` is the contract. A change to a page starts there, as one commit, and the apps follow that commit. Before a commit that changes a flow, the owner of each app reads the draft once against what the system really does and sends corrections, and someone who plays a first-time user goes through the pictures and says where they would give up. Words and shapes of a system are taken from that system (runtime, emulator; real pictures lie in `.private/android/system/` and `.private/ios/system/`), never from memory. If the commit turns out wrong, `design/` changes; the app does not work around it.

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
| `common.app` | Unhand | Unhand | Never translated, always one word |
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

### Tabs (iOS; Android later)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `tab.control` | Control | Điều khiển | The four tabs of the app after setup. iOS first; Android follows later |
| `tab.history` | History | Lịch sử |  |
| `tab.ai` | AI | AI |  |
| `tab.settings` | Settings | Cài đặt |  |

### Onboarding · Welcome (both)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.welcome.title` | Your AI can use your phone. | AI của bạn dùng được điện thoại của bạn. |  |
| `ob.welcome.body.ios` | It taps, types and opens apps for you. Setup has 5 steps and one restart. | AI bấm, gõ và mở app thay bạn. Cài đặt gồm 5 bước, máy khởi động lại một lần. |  |
| `ob.welcome.body.android` | It taps, types and opens apps for you. Setup has 5 steps. | AI bấm, gõ và mở app thay bạn. Cài đặt gồm 5 bước. |  |
| `ob.demo.ask` | Find a café near me that’s open now. | Tìm quán cà phê gần đây còn mở cửa. | ob.demo.*: the drawn request and calls, put into did.open, did.tapOn, did.type |
| `ob.demo.app` | Maps | Bản đồ |  |
| `ob.demo.search` | Search | Tìm kiếm |  |
| `ob.demo.typed` | café | cà phê |  |
| `ob.demo.filter` | Open now | Đang mở cửa |  |
| `ob.welcome.start` | Set it up | Bắt đầu cài đặt |  |
| `ob.welcome.which` | Which AIs work? | Dùng được với AI nào? | Quiet button below. Opens the list of AIs to read, before the owner puts any work in |
| `ob.old.title` | Needs iOS 27 | Cần iOS 27 | iOS, in place of the welcome text, only on an older iOS |
| `ob.old.body` | This iPhone has iOS {version}. Update it in Settings › General › Software Update. | Máy này đang dùng iOS {version}. Cập nhật trong Cài đặt › Cài đặt chung › Cập nhật phần mềm. |  |
| `which.title` | Works with | Dùng được với | Welcome: the AIs it works with |

### Onboarding · 1 Developer Mode (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.dev.title` | Turn on {page} | Bật {page} | {page} is in the language of the phone: Developer Mode / Chế độ nhà phát triển |
| `ob.local.title` | Allow the local network | Cho phép mạng cục bộ | iOS, the first page of step 1. Shown until one offer to pair of ours has been up |
| `ob.local.body` | iPhone asks once: tap Allow. The app uses it to reach this iPhone itself. | iPhone sẽ hỏi một lần: bấm Cho phép. App dùng mạng này để nối với chính iPhone này. | The page has no picture: the sentence says what to tap |
| `ob.dev.body` | Apple requires it to control the screen. | Apple yêu cầu vậy để điều khiển màn hình. |  |
| `ob.dev.go` | Open Settings | Mở Cài đặt | Copies {page}, then opens Settings. The offer to pair is up since the page before |
| `ob.dev.already` | It’s already on | Đang bật sẵn rồi |  |
| `ob.at.settings` | In Settings | Trong Cài đặt | ob.at.*, ob.code: ours, in a drawing: where or when its pieces come |
| `ob.at.restart` | After the restart | Sau khi khởi động lại |  |
| `ob.at.reopen` | Then open Unhand again | Rồi mở lại Unhand |  |
| `ob.code` | Your iPhone passcode | Mật mã iPhone của bạn | Under the drawn dots |
| `ob.dev.why.title` | Not a developer? | Bạn không phải lập trình viên? | Closed question, until the owner has been to Settings |
| `ob.dev.why.body` | You don’t need to be. This app uses Apple’s tools for developers to control the screen. You can turn the mode off in Settings at any time. | Không sao. App này dùng bộ công cụ Apple làm cho lập trình viên để điều khiển màn hình. Muốn tắt chế độ này, vào Cài đặt lúc nào cũng được. |  |
| `ob.dev.paste` | Paste | Dán | ob.dev.paste … ob.dev.turnOn, ob.ask.*, ob.pair.ask, ob.vpn.ask: iOS’s own words, for the drawings. Read from the iOS 26.5 runtime |
| `ob.dev.search` | Search | Tìm kiếm | The empty search field of Settings |
| `ob.dev.autofill` | AutoFill | Tự động điền | Next to Paste in iOS’s edit menu, the bubble above the field |
| `ob.dev.restart` | Restart | Khởi động lại | In a floating panel without a title: Restart (red) at the left, Cancel at the right. iOS’s sentence above them is not drawn: at the size of the drawing nobody can read it |
| `ob.dev.cancel` | Cancel | Hủy | iOS spells it Hủy |
| `ob.dev.turnOn.ask` | Turn On Developer Mode? | Bật Chế độ nhà phát triển? | After the restart. iOS also holds “Ready to Enable Developer Mode” with Enable; in Vietnamese the button is Bật in both |
| `ob.dev.turnOn` | Turn On | Bật |  |

### Onboarding · 2 Pair (iOS). Also “Pair again”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.pair.title` | Pair with Unhand | Ghép đôi với Unhand | The words of the row in Settings, which iOS shows in English on every iPhone |
| `ob.pair.body` | At the bottom of {page}. Only once. | Ở cuối trang {page}. Chỉ làm một lần. |  |
| `ob.pair.on` | Paired | Đã ghép đôi | Only when the owner goes back to this page |
| `ob.pair.ask` | Allow “Unhand” to find devices on local networks? | Cho phép “Unhand” tìm các thiết bị trên mạng cục bộ? | *.ask: the question of the system, drawn before it comes. The words are the system’s |
| `ob.ask.allow` | Allow | Cho phép | iOS’s buttons. Allow is the marked one |
| `ob.ask.deny` | Don’t Allow | Từ chối |  |
| `ob.pair.waiting` | Waiting for you in Settings | Đang chờ bạn bên Cài đặt |  |
| `ob.pair.missing.title` | Can’t find it? | Không tìm thấy? | A disclosure while it waits |
| `ob.pair.missing.body` | Wait 10 seconds, close Settings completely, then open it again. | Chờ 10 giây, đóng hẳn Cài đặt rồi mở lại. |  |
| `ob.pair.task.title` | Pairing iPhone | Ghép đôi iPhone | iOS Live Activity of BGContinuedProcessingTask |
| `ob.pair.task.body` | Find {page} in Settings | Tìm {page} trong Cài đặt |  |
| `ob.pair.task.done` | Paired | Đã ghép đôi |  |
| `ob.pair.task.done.body` | Go back to Unhand | Mở lại Unhand |  |

### Onboarding · 3 Allow the VPN (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.vpn.title` | Allow the VPN | Cho phép VPN |  |
| `ob.vpn.body` | iPhone asks once: tap Allow. Its warning is the same for every VPN; your internet doesn’t go through this one. | iPhone sẽ hỏi một lần: bấm Cho phép. Lời cảnh báo đó VPN nào cũng có; mạng của bạn không đi qua VPN này. | The page has no picture: the sentence says what to tap |
| `ob.vpn.ask` | “Unhand” Would Like to Add VPN Configurations | “Unhand” muốn thêm cấu hình VPN |  |
| `ob.vpn.ask.body` | All network activity on this iPhone may be filtered or monitored when using VPN. | Tất cả hoạt động mạng trên iPhone này có thể được lọc hoặc giám sát khi sử dụng VPN. | iOS’s second line. Drawn too: it is the sentence that worries people |
| `ob.vpn.go` | Add the VPN | Thêm VPN |  |
| `ob.vpn.other.title` | Have another VPN? | Đang dùng VPN khác? | Closed question |
| `ob.vpn.other.body` | iPhone runs one VPN at a time. While Unhand is on, the other one is off. | iPhone chỉ chạy một VPN mỗi lúc. Khi Unhand đang bật thì VPN kia tắt. |  |

### Onboarding · Getting ready (iOS step 3, Android step 3): first start and test on one page

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.start.title` | Getting ready | Đang chuẩn bị |  |
| `ob.start.vpn` | Turning on the VPN | Đang bật VPN | The one line under the title; it changes as the start goes on |
| `ob.start.phone` | Connecting to iPhone | Đang nối với iPhone |  |
| `ob.start.image` | Downloading Apple’s tools, 20 MB, only once | Đang tải công cụ của Apple, 20 MB, chỉ một lần | Only if Apple’s control package is missing; the app learns that once it has reached the iPhone |
| `ob.start.test` | Now it taps by itself | Giờ máy tự bấm thử | While the test runs |
| `ob.start.ready.ios` | This iPhone is ready | iPhone này đã sẵn sàng |  |
| `ob.start.ready.android` | This phone is ready | Máy này đã sẵn sàng |  |
| `ob.start.ready.body` | It pressed the button by itself. | Máy vừa tự bấm nút này. |  |

### Onboarding · 4 Connect your AI (both). Also “Add to your AI”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.connect.title` | Which AI do you use? | Bạn dùng AI nào? |  |
| `ob.connect.sees` | The AI you choose sees this phone’s screen. | AI bạn chọn sẽ thấy màn hình máy này. | Below the list, with the row settings.privacy |
| `ai.chatgpt` | Not every account | Tuỳ tài khoản | ai.*: the short tag at the end of each row. The names are not translated |
| `ai.claude` | Not tried yet | Chưa thử |  |
| `ai.claudecode` | On a computer | Trên máy tính |  |
| `ai.codex` | On a computer | Trên máy tính |  |
| `ai.gemini` | USA only, not tried | Chỉ ở Mỹ, chưa thử |  |
| `ai.other` | Another AI | AI khác |  |
| `ai.other.body` | If it takes MCP servers | Nếu thêm được MCP |  |
| `guide.title` | Add to your AI | Thêm vào AI |  |
| `guide.add` | Add it to {ai} | Thêm vào {ai} | For another AI: guide.title |
| `guide.secret` | This address is the key to your phone. You can change it in Settings. | Địa chỉ này là chìa khoá vào máy bạn. Đổi được trong Cài đặt. | The one line under the title |
| `guide.go` | Copy address, open {ai} | Chép địa chỉ, mở {ai} | ChatGPT, Claude, Gemini. Opens the page where that AI takes the address. Afterwards ob.connect.added becomes the main button |
| `guide.computer` | Use my computer | Làm trên máy tính | Share sheet with the address and the page to open |
| `shot.search` | Paste into Search | Dán vào ô Tìm kiếm | shot.*: ours, one line under a real screenshot. The app has copied the name of the page |
| `shot.dev.restart` | Turn it on, tap Restart | Bật lên, bấm Khởi động lại |  |
| `shot.dev.turnOn` | After the restart, tap Turn On | Khởi động lại xong, bấm Bật |  |
| `shot.pair.row` | Tap the row with Unhand, then enter your passcode | Bấm dòng có chữ Unhand, rồi nhập mật mã | It names the passcode because iOS may not let anyone take a picture of that page |
| `shot.allow` | Tap Allow | Bấm Cho phép | iOS |
| `shot.a.app` | Tap Unhand | Bấm Unhand | Android |
| `shot.a.ok` | Tap OK, then go back | Bấm OK, rồi quay lại |  |
| `shot.a.menu` | Tap the three dots, top right | Bấm dấu ba chấm ở góc trên bên phải |  |
| `shot.a.unblock` | Tap Allow restricted settings | Bấm Cho phép các chế độ cài đặt bị hạn chế | Android’s own words for the menu item |
| `shot.a.switch` | Turn on the switch | Bật công tắc |  |
| `shot.a.allow` | Tap Allow | Bấm Cho phép |  |
| `shot.gpt.add` | Tap Add, then Add custom MCP server | Bấm Add, rồi Add custom MCP server | ChatGPT’s page is in English |
| `shot.gpt.url` | Paste the address into Server URL | Dán địa chỉ vào ô Server URL |  |
| `shot.gpt.auth` | Change OAuth to No authentication | Đổi OAuth thành No authentication |  |
| `shot.gpt.create` | Tick the box, tap Create as a plugin | Đánh dấu ô, bấm Create as a plugin |  |
| `guide.claude.1` | Tap + Add, then Add custom connector | Bấm + Add, rồi Add custom connector | guide.<ai>.1–3: the lines for an AI whose page nobody has shot. Its own words stay in English |
| `guide.claude.2` | Paste the address, tap Continue | Dán địa chỉ, bấm Continue |  |
| `guide.claude.3` | Choose No sign-in, tap Add | Chọn No sign-in, bấm Add |  |
| `guide.gemini.1` | Open Settings, then Connected Apps | Mở Settings, rồi Connected Apps |  |
| `guide.gemini.2` | Under Custom apps, paste the address | Ở mục Custom apps, dán địa chỉ |  |
| `guide.gemini.3` | Tap Next | Bấm Next |  |
| `guide.other.1` | Find where it adds a custom MCP server | Tìm chỗ thêm MCP server riêng | Its page may use other words |
| `guide.other.2` | Paste the address | Dán địa chỉ |  |
| `guide.other.3` | When it shows a number, tap it here | Khi nó hiện số, bấm số đó ở đây | With the address that signs in |
| `guide.at` | On the page that opens | Ở trang vừa mở ra | Ours, in the drawing of an AI’s page |
| `guide.chatgpt.install` | Then install the plugin | Rồi cài plugin đó | Ours, under the drawing of ChatGPT’s page: one more tap after Create as a plugin (docs/clients.md, step 4). Nobody wrote down what its button says, so no button is drawn |
| `ob.connect.added` | I’ve added it | Tôi thêm xong rồi | Main button once the address or the command was copied or shared. It stays with a relay that says hello: a hello can be missed |
| `guide.command.title` | Run this on your computer | Chạy lệnh này trên máy tính | Claude Code, Codex. The command has the address in it |
| `guide.command.send` | Send to my computer | Gửi sang máy tính | Share sheet |
| `guide.command.copy` | Copy command | Sao chép lệnh |  |
| `guide.help` | Don’t see this? | Không thấy mục này? | Disclosure: guide.<ai>.note |
| `guide.more` | Good to know | Nên biết | The same disclosure for Claude Code and Codex |
| `guide.chatgpt.note` | Then your account can’t add it yet. OpenAI promises it for Business, Enterprise and Edu. | Tài khoản của bạn chưa thêm được. OpenAI chỉ hứa cho gói Business, Enterprise và Edu. |  |
| `guide.claude.note` | Free takes one connector. On Team and Enterprise, an owner has to add it. We haven’t tried Claude ourselves. | Gói Free thêm được một connector. Gói Team và Enterprise phải do chủ nhóm thêm. Chúng tôi chưa tự thử với Claude. |  |
| `guide.claudecode.note` | It asks before each new tool. Your address is saved as plain text on that computer. | Claude Code hỏi trước mỗi công cụ mới. Địa chỉ được lưu dạng chữ thường trên máy tính đó. |  |
| `guide.codex.note` | It asks before each change. Your address is saved as plain text on that computer. | Codex hỏi trước mỗi thay đổi. Địa chỉ được lưu dạng chữ thường trên máy tính đó. |  |
| `guide.gemini.note` | Look under Personal Intelligence. Google offers this only in the USA, in English, from age 18. We haven’t tried it. | Tìm trong Personal Intelligence. Google chỉ mở ở Mỹ, bằng tiếng Anh, từ 18 tuổi. Chúng tôi chưa thử. |  |
| `guide.other.note` | It has to take a remote MCP server (Streamable HTTP) without a sign-in. Many AI apps don’t. | AI đó phải nhận MCP server từ xa (Streamable HTTP) không cần đăng nhập. Nhiều app chưa nhận. |  |
| `guide.other.field` | Custom MCP server | MCP server riêng | guide.other.*: the drawing for another AI. Its page may use other words |
| `guide.other.auth` | Sign-in | Đăng nhập |  |
| `guide.other.none` | None | Không |  |
| `add.done` | {ai} has connected | {ai} đã nối được |  |
| `add.done.body` | Ask it something in a new chat. | Giờ nhờ nó một việc trong cuộc chat mới. |  |
| `guide.other.title` | Add it to another AI | Thêm vào AI khác |  |
| `guide.other.note.ios` | It has to take a remote MCP server that signs in (OAuth). | AI đó phải nhận MCP server từ xa có đăng nhập (OAuth). | *.note.ios: the notes for the address that signs in. Android has no sign-in yet and keeps the notes without .ios |
| `guide.asks` | Your iPhone asks you before {ai} gets in. | iPhone sẽ hỏi bạn trước khi {ai} vào được. | The one sentence of Add to your AI with the sign-in address |
| `guide.asks.other` | Your iPhone asks you before the AI gets in. | iPhone sẽ hỏi bạn trước khi AI đó vào được. |  |
| `guide.noNumber` | No page with a number opens? | Không thấy trang hiện số? |  |
| `guide.useKey` | Use the address with the key | Dùng địa chỉ có khoá |  |
| `guide.claudecode.note.ios` | It opens a page with a number: tap the same number on this iPhone. Claude Code asks before each new tool. | Claude Code mở một trang có số: bấm đúng số đó trên iPhone này. Nó hỏi trước mỗi công cụ mới. |  |
| `guide.codex.note.ios` | It opens a page with a number: tap the same number on this iPhone. Codex asks before each change. | Codex mở một trang có số: bấm đúng số đó trên iPhone này. Nó hỏi trước mỗi thay đổi. |  |

### Test (both). The step Getting ready and its own page

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `test.title` | Test | Kiểm tra |  |
| `test.body` | The app calls itself, the way your AI will. | App tự gọi vào chính nó, giống như AI sẽ gọi. |  |
| `test.target` | Button for the AI to press | Ô để AI bấm thử | The test looks for exactly these words on the screen: keep them unique, and unchanged until the round ends |
| `test.pressed` | Pressed | Đã bấm được |  |
| `test.leg.vpn` | VPN | VPN | iOS only |
| `test.leg.access` | Accessibility service | Dịch vụ trợ năng | Android only |
| `test.leg.relay` | Relay | Máy chủ trung gian |  |
| `test.leg.phone` | iPhone’s control service | Phần điều khiển của iPhone | iOS only |
| `test.leg.press` | Read the screen and tap | Đọc màn hình và bấm |  |
| `test.running` | Checking | Đang kiểm tra |  |
| `test.passed` | Everything works | Mọi thứ đều chạy |  |
| `test.failed` | One part isn’t working | Có một chỗ chưa chạy |  |
| `test.vpnSilent` | The VPN didn’t answer. | VPN chưa trả lời. |  |
| `test.missed` | It tapped, but missed the button. | Đã bấm nhưng không trúng nút. |  |
| `test.blocked` | Waiting for the part above. | Chờ phần ở trên chạy trước. |  |
| `test.oddAnswer` | The relay sent an answer the app doesn’t understand. | Máy chủ trung gian trả lời lạ. |  |
| `test.why` | Test | Kiểm tra | Sent as `why`; shows up in History |
| `test.noAnswer` | No answer. | Không trả lời. |  |

### Onboarding · 5 The first request (both), and the end

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ob.try.title` | Ask {ai} this | Nhờ {ai} việc này | For another AI: ob.try.title.other |
| `ob.try.title.other` | Ask your AI this | Nhờ AI việc này |  |
| `ob.try.body` | In a new chat. Then just watch. | Trong cuộc chat mới. Rồi cứ để yên mà xem. |  |
| `ob.try.body.computer` | On your computer. Then watch this phone. | Trên máy tính. Rồi nhìn máy này. | Claude Code, Codex |
| `ob.try.prompt` | Use Unhand to open Maps and find a café near me. | Dùng Unhand mở Bản đồ và tìm quán cà phê gần tôi. |  |
| `ob.try.go` | Copy, open {ai} | Sao chép, mở {ai} | ChatGPT, Claude, Gemini. The others: ob.try.copy |
| `ob.try.copy` | Copy | Sao chép |  |
| `ob.try.waiting` | Waiting for {ai} | Đang chờ {ai} | For another AI: ob.try.waiting.other |
| `ob.try.waiting.other` | Waiting for your AI | Đang chờ AI |  |
| `ob.try.help` | Nothing happens? | Không thấy gì? | Disclosure: one line for the AI, then ob.try.help.unlocked |
| `ob.try.help.at` | Type @ in the chat and choose Unhand. | Gõ @ trong khung chat rồi chọn Unhand. | ChatGPT, Gemini |
| `ob.try.help.plus` | In the chat, choose + › Connectors and turn it on. | Trong khung chat, bấm + › Connectors rồi bật nó lên. | Claude |
| `ob.try.help.command` | Start {ai} again. | Mở lại {ai}. | Claude Code, Codex |
| `ob.try.help.other` | Turn it on for this chat. | Bật nó trong cuộc chat này. | Another AI |
| `ob.try.help.unlocked` | Keep this phone unlocked. | Để máy này mở khoá. |  |
| `ob.try.done` | It works | Chạy được rồi |  |
| `ob.done.keep.ios` | Don’t swipe this app closed. The switch on the next page stops your AI. | Đừng vuốt đóng app này. Muốn AI dừng, gạt công tắc ở trang sau. | The one line under the title |
| `ob.done.keep.android` | The switch on the next page stops your AI. | Muốn AI dừng, gạt công tắc ở trang sau. |  |
| `ob.done.home` | Done | Xong |  |

### Voice (iOS)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `voice.title` | Start it with your voice | Gọi AI bằng giọng nói |  |
| `voice.body` | Opens ChatGPT Voice, then goes home. Speak when it answers. | Mở ChatGPT Voice rồi về màn hình chính. Nghe nó trả lời thì nói. |  |
| `voice.siri` | Siri | Siri |  |
| `voice.siri.say` | “Siri, AI” | “Siri, AI” | English also “Start AI”, “Talk to AI”; Vietnamese also “Bật AI”, “Nói chuyện với AI” |
| `voice.siri.body` | Nothing to set up | Không cần cài gì |  |
| `voice.siri.cost` | No extra battery use | Không tốn thêm pin |  |
| `voice.back` | Back Tap | Back Tap | Apple’s name in both languages |
| `voice.back.body` | Tap the back of the iPhone twice | Gõ 2 lần vào lưng máy |  |
| `voice.back.cost` | Uses more battery | Tốn thêm pin |  |
| `voice.vocal` | Vocal Shortcuts | Vocal Shortcuts |  |
| `voice.vocal.body` | Your own phrase, without “Siri” | Câu gọi riêng, không cần “Siri” |  |
| `voice.vocal.cost` | Keeps the microphone on | Giữ micro luôn mở |  |
| `voice.measured` | Both keep running after you close this app. On an iPhone 14 Plus they took 10–13% of the processor. | Hai cách này vẫn chạy khi đã đóng app. Trên iPhone 14 Plus chúng tốn 10–13% CPU. | Back Tap and Vocal Shortcuts |
| `voice.shortcut` | To use Back Tap or Vocal Shortcuts | Để dùng Back Tap hoặc Vocal Shortcuts |  |
| `voice.shortcut.body` | Make a shortcut with “Talk to AI”, then choose it in Settings › Accessibility. | Tạo phím tắt với “Nói chuyện với AI”, rồi chọn nó trong Cài đặt › Trợ năng. |  |
| `voice.shortcut.open` | Open Shortcuts | Mở Phím tắt |  |
| `voice.needs` | For voice you need | Muốn dùng giọng nói thì cần |  |
| `voice.needs.1` | ChatGPT, with Unhand added | ChatGPT đã thêm Unhand |  |
| `voice.needs.2` | Its Permission set to Allow all tools | Permission đặt là Allow all tools |  |
| `voice.needs.3` | An unlocked phone | Điện thoại đang mở khoá |  |
| `voice.idle` | Turns itself off after 15 minutes without a command. | Sau 15 phút không có lệnh nào thì tự tắt. | When it was started without opening the app |

### Onboarding · Android only

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `a.access.title` | Turn on accessibility | Bật trợ năng |  |
| `a.access.body` | It lets your AI see the screen and tap. You can turn it off any time. | Để AI thấy màn hình và bấm được. Muốn tắt lúc nào cũng được. |  |
| `a.access.list` | Downloaded apps | Ứng dụng đã tải xuống | Android’s heading above Unhand in the list; “Installed apps” on some phones |
| `a.access.off` | Off | Đang tắt | Android’s second line of the row |
| `a.access.drawn` | Use Unhand | Sử dụng tính năng Unhand | The drawn switch in step 3 |
| `a.access.dialog` | Allow Unhand to have full control of your device? | Cho phép Unhand toàn quyền kiểm soát thiết bị của bạn? | Android’s own words, checked on Android 15. Its three buttons stand one below the other |
| `a.allow` | Allow | Cho phép | Android’s own buttons |
| `a.deny` | Deny | Từ chối |  |
| `a.uninstall` | Uninstall | Gỡ cài đặt | Android’s third button in that question |
| `a.access.go` | Open Accessibility | Mở Trợ năng |  |
| `a.access.on` | Accessibility is on | Trợ năng đã bật |  |
| `a.restricted.first.title` | Android may say no at first | Lần đầu Android có thể chặn | Only when Android says the app was installed from a file (Android 13 or later) and the service was never on. “May”: not every phone refuses |
| `a.restricted.first` | It does that to apps from a file. Tap OK, then go back. | Android làm vậy với app cài từ file. Bấm OK rồi quay lại. |  |
| `a.restricted.row` | Controlled by Restricted Setting | Do chế độ Cài đặt hạn chế kiểm soát | Android’s second line of the greyed row |
| `a.restricted.warning` | App was denied access | Ứng dụng đã bị từ chối cấp quyền | Android 15’s warning, for the drawing: dark also in light mode. Android 13 and 14: Restricted setting |
| `a.restricted.ok` | OK | OK |  |
| `a.restricted.title` | Unblock Unhand | Mở chặn cho Unhand | Android 13 or later. Shown once the owner came back and the service is still off |
| `a.restricted.body` | Android does this to every app from outside Google Play. Then go back. | Android làm vậy với mọi app cài ngoài Google Play. Xong thì quay lại. |  |
| `a.restricted.go` | Open App info | Mở Thông tin ứng dụng |  |
| `a.restricted.page` | App info | Thông tin ứng dụng | Android’s title of that page, for the drawing |
| `a.restricted.drawn` | Allow restricted settings | Cho phép các chế độ cài đặt bị hạn chế | In the drawn ⋮ menu |
| `a.restricted.unlock` | Your PIN or fingerprint | Mã PIN hoặc vân tay của bạn | Ours, under the drawn dots: Android asks to unlock before it allows |
| `a.restricted.not` | It wasn’t blocked | Máy không chặn | Quiet button: back to the page with the switch |
| `a.battery.title` | Let it run in the background | Cho phép chạy nền |  |
| `a.battery.body` | Otherwise Android may cut the connection. | Không thì Android có thể ngắt kết nối. |  |
| `a.battery.dialog` | Let app always run in background? | Cho phép ứng dụng luôn chạy trong nền? | Android’s own words |
| `a.battery.go` | Allow background use | Cho phép chạy nền |  |
| `a.battery.on` | Background use is allowed | Chạy nền: đã bật |  |
| `a.battery.skip` | Not now | Để sau |  |
| `a.service.about` | Lets the AI you connect see your screen and use this phone for you. Turn it off here or in the app to stop at once. | Cho phép AI của bạn xem màn hình và thao tác thay bạn. Tắt công tắc trong app để dừng ngay. | android:description of the service |

### Home

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `home.live.ios` | Your AI can use this iPhone | AI dùng được iPhone này | Both switches on, all ready |
| `home.live.android` | Your AI can use this phone | AI dùng được máy này | Both switches on, all ready |
| `home.live.ai` | {ai} is using this phone | {ai} đang dùng máy này | Android, while a command runs |
| `home.paused` | Control is off | Điều khiển đang tắt |  |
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
| `home.address.warn` | Anyone with this address can use your phone. | Ai có địa chỉ này cũng dùng được máy của bạn. |  |
| `home.guide` | Add to your AI | Thêm vào AI của bạn |  |
| `home.test` | Check the connection | Kiểm tra kết nối |  |
| `home.talk` | Talk to AI | Nói chuyện với AI |  |
| `home.talk.body` | Opens ChatGPT Voice | Mở ChatGPT Voice |  |
| `home.talk.setup` | Set up Siri, Back Tap and more | Cài Siri, Back Tap và cách khác | iOS |
| `home.finish` | Finish setting up | Làm nốt phần cài đặt | Card while onboarding was left before Connect or Test |
| `home.finish.body` | Next: {step} | Tiếp theo: {step} |  |
| `home.finish.test` | check this phone | kiểm tra máy | home.finish.*: {step} of home.finish.body |
| `home.finish.connect` | connect your AI | nối với AI |  |
| `home.finish.try` | make the first request | nhờ AI việc đầu tiên |  |
| `home.recent` | History | Lịch sử |  |
| `home.recent.empty` | What your AI does here shows up in this list. | AI làm gì trên máy này sẽ hiện ở đây. |  |
| `home.recent.all` | See all ({n}) | Xem tất cả ({n}) |  |
| `home.settings` | Settings | Cài đặt | Label of the gear |
| `home.live.ai.ios` | {ai} is using this iPhone | {ai} đang dùng iPhone này | While a command runs. Needs the core to tell the app |
| `home.finish.go` | Connect your AI | Nối với AI |  |
| `home.last` | {ai} used it {when} | {ai} dùng {when} | Under the card of Control, read from History. {when}: “5 minutes ago”, or home.last.now |
| `home.last.now` | just now | vừa xong |  |
| `home.last.title` | Last request | Yêu cầu gần nhất |  |

### States of “Allow control”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `control.off` | Off | Đang tắt |  |
| `control.off.body` | Nothing here can be read or tapped. | AI không đọc hay bấm được gì. |  |
| `control.problem` | Not running | Chưa chạy được | + the reason, + Try again |
| `control.loading` | Loading Apple’s control package | Đang nạp gói điều khiển của Apple | iOS |
| `control.loading.body` | About 20 MB, only once. | Khoảng 20 MB, chỉ cần một lần. | iOS |
| `control.starting` | Starting | Đang bật |  |
| `control.asking` | Choose Allow when iPhone asks about the VPN. | iPhone hỏi về VPN thì chọn Cho phép. | iOS |
| `control.ready` | Ready | Sẵn sàng |  |
| `control.airplane` | Control is open | Đã mở được phần điều khiển | iOS: ready, no network |
| `control.airplane.body` | Now turn off Airplane Mode. | Giờ tắt Chế độ máy bay. |  |
| `control.wifi` | Needs Wi-Fi once | Cần Wi-Fi một lần | iOS, mobile-data |
| `control.pairAgain` | Needs pairing again | Cần ghép đôi lại | iOS, pairing-rejected. Button: Pair again |
| `control.unreachable` | Can’t control the phone yet | Chưa điều khiển được | + the reason, + Try again |
| `control.access` | Accessibility is off | Chưa bật trợ năng | Android. Button: Open Accessibility |
| `control.access.body` | Your AI can’t see or tap anything. | AI chưa xem hay bấm được gì. |  |
| `control.battery` | Android may stop it in the background | Android có thể tự tắt app khi chạy nền | Android, note under Ready. Button: Allow background use |
| `control.keep` | Works in other apps too. Swiping this app closed turns it off. | Vẫn chạy khi bạn dùng app khác. Vuốt đóng app này là tắt. |  |
| `control.live.body` | Turn off Allow control to stop it at once. | Tắt Cho phép điều khiển là AI dừng ngay. |  |

### States of “MCP on”

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `mcp.off` | Closed | Đang tắt |  |
| `mcp.off.body` | Your AI keeps the address. Turn this on to use it again. | AI vẫn giữ địa chỉ. Bật lại là dùng được. |  |
| `mcp.waitControl` | Waiting for Allow control above | Đang chờ phần điều khiển ở trên |  |
| `mcp.waitNetwork` | Waiting for a network | Đang chờ có mạng |  |
| `mcp.connecting` | Connecting to the relay | Đang nối máy chủ trung gian | A reason from the core goes in the detail line |
| `mcp.on` | Open | Đang bật | Not “On”: next to “MCP on” that reads wrong when it is off |
| `mcp.waitNetwork.body` | It connects by itself when the network is back. | Có mạng lại là tự nối. |  |
| `mcp.connecting.body` | It keeps trying by itself. | App đang tự thử lại. |  |
| `mcp.again` | Connect again | Kết nối lại | Off, then on, in one tap |
| `mcp.isOff` | MCP is off | MCP đang tắt | On Control, when MCP was switched off in the AI tab |
| `mcp.turnOn` | Turn on MCP | Bật MCP |  |

### Why it doesn’t work (Words.explain)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `why.unpaired` | Open Unhand and pair first. | Mở Unhand rồi ghép đôi trước. | unpaired; Siri says it too |
| `why.stopped` | Pairing didn’t finish. Try again. | Chưa ghép đôi xong. Thử lại nhé. | stopped; also after 4 minutes |
| `why.no-wifi` | Connect to Wi-Fi first. | Nối Wi-Fi trước đã. | no-wifi |
| `why.local-network` | Turn on Local Network in Settings › Apps › Unhand. | Bật Mạng cục bộ trong Cài đặt › Ứng dụng › Unhand. | local-network |
| `why.vpn-refused` | iPhone needs your Allow. Your internet doesn’t go through this VPN. | Cần bạn chọn Cho phép. Mạng của bạn không đi qua VPN này. | vpn-refused |
| `why.vpn` | Turn off your other VPN first. iPhone runs one at a time. | Tắt VPN khác trước. iPhone chỉ chạy một VPN mỗi lúc. | vpn, tunnel-off: ours didn’t start. The app can’t see another VPN, so it says what helps most often |
| `why.pairing-rejected` | iPhone no longer accepts the earlier pairing. | iPhone không nhận lần ghép đôi trước nữa. | pairing-rejected |
| `why.mobile-data` | Starting needs Wi-Fi. No Wi-Fi? Turn on Airplane Mode until control is open, then turn it off. | Lúc mới bật cần Wi-Fi. Không có thì bật Chế độ máy bay tới khi mở được điều khiển, rồi tắt đi. | mobile-data |
| `why.pairing-service-not-found` | Try again. If that doesn’t help, restart the iPhone. | Thử lại. Vẫn vậy thì khởi động lại iPhone. | pairing-service-not-found |
| `why.restart-needed` | Restart the iPhone, then open this app. | Khởi động lại iPhone rồi mở app này. | restart-needed |
| `why.download` | Couldn’t download Apple’s control package. Check your connection. | Chưa tải được gói điều khiển của Apple. Kiểm tra mạng. | download |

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
| `history.steps` | {n} steps<br>One: {n} step | {n} bước | Was “calls” |
| `history.onPhone.ios` | Kept only on this iPhone. | Chỉ lưu trên iPhone này. | Followed by pics.rule and pics.change |
| `pics.rule` | Screenshots are deleted after {keep}. | Ảnh màn hình tự xoá sau {keep}. | Above the steps of a conversation, and under the list. {keep}: pics.24h, pics.7d or pics.30d |
| `pics.change` | Change | Đổi |  |
| `pics.title` | Keep screenshots for | Giữ ảnh màn hình | The sheet, from History and from Settings |
| `pics.body` | The steps stay. Only the screenshots go. | Các bước vẫn còn, chỉ ảnh bị xoá. |  |
| `pics.24h` | 24 hours | 24 giờ |  |
| `pics.7d` | 7 days | 7 ngày |  |
| `pics.30d` | 30 days | 30 ngày |  |
| `pic.gone` | Screenshot deleted after {keep} | Ảnh đã tự xoá sau {keep} | Where the screenshot was. {keep} as in pics.rule |
| `step.details` | Technical details | Chi tiết kỹ thuật |  |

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
| `settings.signIns` | AIs that signed in | AI đã đăng nhập | iOS. Row in Settings, to the page with the address without a key and the list |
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
| `set.phone` | This iPhone | iPhone này |  |
| `privacy.history` | History stays on this iPhone. A screenshot is deleted once it is {keep} old and the app is open. | Lịch sử chỉ nằm trên iPhone này. Ảnh màn hình quá {keep} sẽ bị xoá khi app đang mở. | Where your data goes. {keep} as in pics.rule. Deleting by age runs only while the app is open |
| `lang.note` | iPhone’s own questions and Siri stay in the iPhone’s language. | Câu hỏi của iPhone và Siri vẫn theo ngôn ngữ của iPhone. | Under the list of languages, which is chosen in the app |

### Signing in (iOS, a trial)

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `signin.ask.title` | {ai} wants to use this iPhone | {ai} muốn dùng iPhone này | signin.*: iOS, a trial (docs/protocol.md, Signing in). Not drawn yet. Over everything, when an AI asks to sign in |
| `signin.ask.body` | Tap the number that its sign-in page shows. | Bấm số đang hiện trên trang đăng nhập của nó. | Three numbers follow, one of them the page’s |
| `signin.ask.sure` | The access goes to {host}. | Quyền truy cập thuộc về {host}. | The relay knows the name for that host: Claude, ChatGPT, Gemini |
| `signin.ask.unsure` | The access goes to {host}. It calls itself {ai}; nobody has checked that. | Quyền truy cập thuộc về {host}. Tên {ai} là tự xưng, chưa ai kiểm tra. |  |
| `signin.ask.local` | The access goes to a program on a computer. It calls itself {ai}; nobody has checked that. | Quyền truy cập thuộc về một chương trình trên máy tính. Tên {ai} là tự xưng, chưa ai kiểm tra. | Claude Code, Codex and the like |
| `signin.ask.notYou` | Not adding an AI right now? Tap Don’t Allow. | Bạn không đang thêm AI nào? Bấm Không cho phép. |  |
| `signin.ask.deny` | Don’t Allow | Không cho phép |  |
| `signin.address.title` | Address with sign-in | Địa chỉ có đăng nhập |  |
| `signin.address.body` | A trial. This address is no secret: an AI that gets it has to ask you here first. | Bản thử. Địa chỉ này không cần giữ kín: AI nhận được nó phải hỏi bạn ở đây trước. | Under the address, in place of home.address.warn |
| `signin.list.title` | Signed in | Đã đăng nhập |  |
| `signin.list.none` | No AI has signed in yet. | Chưa có AI nào đăng nhập. |  |
| `signin.list.since` | {host} · since {date} | {host} · từ {date} | Second line of a row: claude.ai · since 30 Dec 2026 |
| `signin.list.local` | A program on a computer | Một chương trình trên máy tính | In place of the host |
| `signin.remove` | Remove access | Gỡ quyền truy cập | A tap on a row asks first |
| `signin.remove.ask` | Remove {ai}’s access? | Gỡ quyền truy cập của {ai}? |  |
| `signin.remove.body` | It has to sign in again before it can use this iPhone. | Nó phải đăng nhập lại mới dùng được iPhone này. |  |

### The AI tab (iOS): the AIs that can get in, and the question when one signs in

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `ai.used` | Used this iPhone | Đã dùng iPhone này |  |
| `ai.none` | No AI has used this iPhone yet. | Chưa có AI nào dùng iPhone này. |  |
| `ai.addMore` | Add another AI | Thêm AI khác |  |
| `ai.can` | Can use this iPhone | Dùng được iPhone này | ai.*, key.*: the sheet of one AI in the AI tab |
| `ai.goes` | Access goes to | Quyền truy cập thuộc về |  |
| `ai.since` | Signed in | Đăng nhập từ |  |
| `ai.lastUsed` | Last used | Dùng lần cuối |  |
| `ai.how` | Got in with | Vào bằng |  |
| `ai.keyAddress` | Address with the key | Địa chỉ có khoá |  |
| `ai.history` | What it did | Xem nó đã làm gì |  |
| `ai.key.cut` | To cut it off, change the address. Every AI that has the address then needs the new one. | Muốn chặn thì đổi địa chỉ. Khi đó mọi AI đang giữ địa chỉ cũ đều phải thêm địa chỉ mới. |  |
| `key.noAsk` | With it, the iPhone doesn’t ask. | Dùng địa chỉ này thì iPhone không hỏi. |  |
| `key.how` | Paste it as the server address and choose No authentication. | Dán vào ô địa chỉ server và chọn No authentication. |  |
| `ask.wrong` | That wasn’t the number | Không phải số đó | ask.*: the endings of the question when an AI signs in |
| `ask.wrong.body` | {ai} was not let in. To try again, start from its page. | {ai} chưa vào được. Muốn thử lại, hãy bắt đầu lại từ trang của nó. |  |
| `ask.late` | The question ran out | Hết thời gian trả lời |  |
| `ask.late.body` | It waits two minutes. {ai} was not let in. To try again, start from its page. | Câu hỏi chỉ chờ hai phút. {ai} chưa vào được. Muốn thử lại, hãy bắt đầu lại từ trang của nó. |  |
| `ask.ok` | OK | OK |  |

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
| `talk.ways` | Without opening this app | Không cần mở app này |  |
| `setup.go` | Set it up for me | Cài giúp tôi | setup.*: the app does the taps for Back Tap itself. Not built; run only in parts, on an iPhone in English |
| `setup.hint` | The app taps in Settings by itself, for about a minute. Don’t touch the screen. | App sẽ tự bấm trong Cài đặt, khoảng một phút. Đừng chạm vào màn hình. |  |
| `setup.title` | Setting up Back Tap | Đang cài Back Tap |  |
| `setup.1` | Make a shortcut with “Talk to AI” | Tạo phím tắt “Nói chuyện với AI” |  |
| `setup.2` | Open Back Tap in Settings | Mở Back Tap trong Cài đặt |  |
| `setup.3` | Choose Double Tap, then the shortcut | Chọn Double Tap, rồi chọn phím tắt |  |
| `setup.4` | Come back here | Quay lại đây |  |
| `setup.hands` | Don’t touch the screen. Touching it stops the setup. | Đừng chạm vào màn hình. Chạm là dừng. |  |
| `setup.away` | Settings is in front now. The app is tapping by itself. | Lúc này Cài đặt đang mở. App đang tự bấm. |  |
| `setup.done` | Back Tap is set | Đã cài xong Back Tap |  |
| `setup.done.body` | Tap the back of the iPhone twice to try it. | Gõ 2 lần vào lưng máy để thử. |  |
| `setup.stopped` | It stopped before the end | Đã dừng giữa chừng |  |
| `setup.stopped.body` | It couldn’t find the next row. If you touched the screen, try again. | App không tìm thấy dòng tiếp theo. Nếu bạn vừa chạm màn hình, hãy thử lại. |  |
| `setup.self` | I’ll do it myself | Tôi tự làm |  |
| `setup.on` | On | Đang bật |  |
| `manual.title` | Set up Back Tap yourself | Tự cài Back Tap | manual.*: the same by hand, when the app’s own taps stop |
| `manual.1` | In Shortcuts, tap +, then add “Talk to AI” | Trong Phím tắt, bấm +, rồi thêm “Nói chuyện với AI” |  |
| `manual.2` | In Settings, open Accessibility › Touch › Back Tap | Trong Cài đặt, mở Trợ năng › Cảm ứng › Back Tap |  |
| `manual.3` | Tap Double Tap and choose the shortcut | Bấm Double Tap rồi chọn phím tắt đó |  |
| `vocal.title` | Want your own phrase? | Muốn dùng câu gọi riêng? | Closed until asked: Vocal Shortcuts keeps the microphone on |
| `vocal.body` | iPhone can listen for a phrase without “Siri”. It keeps the microphone on, which uses battery. The app opens the page; then you say your phrase. | iPhone nghe được một câu gọi riêng, không cần “Siri”. Cách này giữ micro luôn mở nên tốn pin. App mở sẵn trang, rồi bạn đọc câu gọi. |  |
| `vocal.go` | Open Vocal Shortcuts for me | Mở giúp trang Vocal Shortcuts |  |
| `talk.help` | It doesn’t answer? | AI không trả lời? |  |
| `talk.help.body` | ChatGPT needs Unhand added, with its Permission set to Allow all tools. Keep the iPhone unlocked. | ChatGPT phải thêm Unhand rồi, và Permission đặt là Allow all tools. Để iPhone mở khoá. |  |

### Strings the system shows

| Key | English | Vietnamese | Note |
| --- | --- | --- | --- |
| `sys.localNetwork` | Unhand uses it to reach this iPhone itself, so your AI can control it. | Unhand dùng nó để nối với chính iPhone này, nhờ vậy AI mới điều khiển được máy. | NSLocalNetworkUsageDescription |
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
