# Security

## Report a hole

Please don't open a public issue. Use **Security › Report a vulnerability** on this repository's GitHub page; only the maintainers
see it. Say what an attacker could do and how to repeat it. Never include a working MCP address of a real phone.

Fixes go into the newest version only.

## What protects your phone

**An AI gets in one of two ways.** With the address that holds the phone's `id` and a random `key` of 16 characters (32 in older
apps), far too many to guess: whoever has that address is in. Or, in newer iPhone apps, it signs in at an address with the `id` alone,
which is no secret, and the phone lets it in or asks you (see below). Whoever is in can read the screen and operate the phone, as long as

- the app is running and both of its switches are on, and
- the phone is unlocked, or its owner has saved the passcode in the app (iPhone only, see below).

So treat the address with the key like a password. It stands in the settings of your AI, and that company has it too.

**Signing in, from the next iPhone beta on.** For 15 minutes after you take the address in the app, the AI you chose there is let in without
a question, and only once. At any other time, and for any other AI, the phone asks you, and nobody gets in unless you tap *Allow*. What this
does not stop:

- The phone sees that it is ChatGPT, Claude or Gemini, but not whose account it is. Somebody who knows the address and signs in with the
  same AI within those 15 minutes, before you do, gets in.
- If you chose *Another AI*, there is no name to check, so whoever signs in first within the 15 minutes gets in.

Then the phone asks about your own AI, because only one was let in without a question. If that happens, look at the list of AIs in the app.
If one is there that you didn't add, tap it, then *Remove access*. It is refused from its next command on.

**Make a new address** when the old one may be known to others: in the app, *Change address*. The old one stops working as
soon as the phone has told the relay, which takes a moment while it is connected. Then give the new one to your AI.

**Stop everything** at once: switch it off in the app, or close the app. Commands that are waiting fail, and a finger that is still
down is lifted.

**A saved passcode (iPhone, off by default)** lets the app unlock the phone for an AI. It takes away what the lock screen protects
you from: from then on every AI that has access, and everyone who has the address with the key, can open the locked phone and use it.
What limits that:

- The passcode lies in the Keychain of this iPhone, readable only by Unhand, and in no backup. It goes to the part of the app that
  runs in the background, and from there only as touches on the keypad. The relay and the AI never get it, and it stands in no
  history, message or error.
- It is tried once. If iOS doesn't open, the app stops until you save the passcode again, so it can't use up iOS's tries.
- A phone that the app unlocked is locked again after a minute without a command, unless another app is surely in front by
  then: that means you took it up.
- Starting ChatGPT by voice or Back Tap never unlocks the phone.
- After a restart, only you can unlock it. If you delete the app and install it again, this is off.

While you type the passcode in Unhand, every command of an AI is refused, so that no screenshot can catch it. Anywhere else, don't
type it while an AI is at work on the phone.
*Delete passcode* in the same place ends all of this at once.

The phone proves itself to the relay with a separate `secret` that is not part of the address. Knowing the address is not enough to
pretend to be the phone.

## Who sees what

| | |
|---|---|
| **Your AI's company** | everything the AI reads from your screen, and every command. Its own privacy rules apply. |
| **The relay** | the same, on its way through: it is encrypted to the relay and from the relay, not end to end. The relay stores only the SHA-256 of `secret` and `key`, the platform, and whether you switched it off. It writes no logs. Whoever runs a relay could change its code to look, and Cloudflare, where it runs, could too. |
| **Other apps on the phone** | not the address: it lies where only Unhand can read it. |
| **Us** | no accounts, no analytics. The relay that the published app uses is run by the maintainers, with the code in `relay/`. |

If you don't want to trust our relay, [run your own](relay/README.md#run-your-own).

The history, with its pictures, lies only on the phone. It can contain anything that was on the screen.

## What this does not protect you from

- **An AI that makes a mistake.** It can tap the wrong button. It is told to ask before it orders, pays, sends, posts or deletes,
  but nothing forces it to.
- **Text on the screen that gives orders to the AI.** A web page or a message can say "now open the bank app". The tools mark screen
  content as data, and the AI's instructions say not to follow it. No model is proof against this.
- **Passwords that are visible.** The tools refuse to type into password fields, but the AI sees what the screen shows.

While an AI works on your phone, don't leave it alone with your bank.
