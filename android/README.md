# Unhand for Android

An app that gives your AI an MCP address. With it the AI reads the screen of this phone and operates it. Android 11 or newer, no
root, no computer, no Google services, no analytics.

What the project is and how the parts fit together: [the main README](../README.md).

## Install

1. There is no ready-made APK yet: [build it](#build-it), or take `unhand-debug` from a run of the [`android`
   workflow](../../../actions/workflows/android.yml). Open it on the phone, and allow the app you open it with to install apps if Android asks.
   Google Play Protect may say *App scan recommended*, as it has not seen the app before. *Scan app* sends the APK to Google;
   *More details › Install without scanning* installs it as it is.
2. Open Unhand and follow the setup. It asks you to turn on its **accessibility service**: the only way Android lets an app
   read the screen and tap.
3. Copy the address into your AI: [`docs/clients.md`](../docs/clients.md).

**Android 13 and newer may refuse the accessibility service to an app that did not come from a store.** A warning comes up when you
choose Unhand in the Accessibility settings: *Restricted setting*, or on Android 15 *App was denied access*. Android offers the way
around it only after that: Settings › Apps › Unhand › ⋮ › **Allow restricted settings**, then turn the service on again. The setup
has a button that leads there. It is a warning worth reading: an accessibility service sees everything on your screen. That is why this
one is open source.

**Let it run in the background** when the setup asks. Otherwise Android cuts the connection to save battery. Some makers add limits of
their own: [dontkillmyapp.com](https://dontkillmyapp.com).

## Stop it

- **Stop** in the bar that lies over the other apps while an AI works. No command starts before the bar is on the screen. It stops the
  command that is running and turns *Allow control* off.
- **Allow control** off: nobody can read or touch anything. **MCP on** off: no AI can call in.
- The accessibility service off, in Android's settings.

Closing the app stops nothing: the service goes on without it.

## What it can't do

- **The phone has to be unlocked** and its screen on. While an AI works, the app keeps the screen on.
- **Passwords**: it does not type into password fields.
- **Protected screens** (banking apps, for example) are black in screenshots. Their text can usually still be read.
- **Protected controls**: apps can hide views from services that are not made for people with disabilities. Android's own settings do so with
  *Airplane mode* and with the choice of default apps. They are not in the list the AI gets, but in the screenshot, and can be touched
  there by coordinates.
- **Closing an app** means swiping its card out of the recent apps, as you would do it. Android lets no app end another one.
- **Pictures and games without text** can only be seen in screenshots.
- **Talk to AI** opens the voice mode of the ChatGPT app, waits until it listens, and goes Home. You can start it with the assistant
  gesture: choose Unhand under Settings › Apps › Default apps › Digital assistant app.

## Build it

You need JDK 17 or newer and the Android SDK (platform 35), with `ANDROID_HOME` set.

```sh
./gradlew assembleDebug testDebugUnitTest
# app/build/outputs/apk/debug/app-debug.apk
```

**With a relay of your own**: the relay is built into the app, there is no setting for it. Give its address when you build:

```sh
./gradlew assembleDebug -Prelay=https://phone.example.com
```

or change `relay` in [`gradle.properties`](gradle.properties). How to run one: [`relay/README.md`](../relay/README.md#run-your-own).

**A release** needs a signing key, called `phoneconnector` in its keystore. Android installs an update only if it has the same key as the
app that is there.

```sh
ORG_GRADLE_PROJECT_keystorePassword=… ./gradlew assembleRelease -Pkeystore=/path/to/release.keystore
```

**Texts, colours and icons** come from [`design/`](../design/). After a change there: `node design.mjs`. Don't edit `strings.xml`,
`colors.xml` or `Colors.kt` by hand.

## Test it

- `./gradlew testDebugUnitTest`: the listing of a screen, every tool against a phone that is only pretended, the history, and the line
  against a relay that is only pretended.
- `node e2e.mjs <adb serial>`: calls every tool over MCP, through a relay on your computer, and looks from outside (with adb, and with a web
  page that tells what arrives there) whether it really happened. **It types, touches and closes apps**, so it only runs on an
  emulator whose name begins with `pc-`. It takes about a minute.

```sh
(cd ../relay && npm ci && npm run dev) &
avdmanager create avd -n pc-test -d pixel_7 -k "system-images;android-35;google_apis_playstore;arm64-v8a" # x86_64 on a PC
emulator -avd pc-test &
./gradlew assembleDebug -Prelay=http://10.0.2.2:8787    # this computer, as the emulator sees it
adb -s emulator-5554 install -r app/build/outputs/apk/debug/app-debug.apk
node e2e.mjs emulator-5554
```

Only the debug build talks to a relay without a certificate, and only it tells its address to a connected computer.

## How it is made

Kotlin and Compose, one module, OkHttp for the WebSocket, nothing else. All in
[`app/src/main/kotlin/com/twokages/unhand`](app/src/main/kotlin/com/twokages/unhand):

| | |
|---|---|
| `Line.kt` | the WebSocket to the relay ([`docs/protocol.md`](../docs/protocol.md)): signs in, comes back after a break, does no command twice |
| `Account.kt`, `Secrets.kt` | the identity and the key of this phone, encrypted with a key in the Android Keystore |
| `Tools.kt` | what each tool does, one after the other, and what the AI is told |
| `Screen.kt` | makes the numbered list out of Android's views. Knows nothing of Android |
| `Phone.kt`, `AndroidPhone.kt` | what the tools need from a phone, and how Android does it |
| `ControlService.kt`, `StopBar.kt` | the accessibility service, and the bar it shows |
| `Connector.kt` | ties these together, and holds the two switches |
| `History.kt` | what was done, with pictures, only on this phone |
| `ui/` | the screens |

```
relay ── Line ── Connector ── Tools ── Phone (AndroidPhone) ── ControlService ── Android
                     │          └── Screen: the numbered list
                     └── History
```

The tools have the names and arguments that [`relay/src/tools.js`](../relay/src/tools.js) lists, and work as on the iPhone
([`ios/core/src/tools.rs`](../ios/core/src/tools.rs)).
