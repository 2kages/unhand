# Security

## Report a hole

Please don't open a public issue. Use **Security › Report a vulnerability** on this repository's GitHub page; only the maintainers
see it. Say what an attacker could do and how to repeat it. Never include a working MCP address of a real phone.

Fixes go into the newest version only.

## What protects your phone

**The address is the key.** An MCP address holds the phone's `id` and a random `key` of 16 characters (32 in older apps), far too many to
guess. There is no sign-in, and the phone doesn't ask each time: whoever has the address can read the screen and operate the phone, as long as

- the app is running and switched on (on Android: both of its switches), and
- the phone is unlocked, or its owner has saved the passcode in the app (iPhone only, see below).

So treat the address like a password. It stands in the settings of your AI, and that company has it too. The phone can't tell two AIs with
the same address apart for certain: the name in the history is what the AI says of itself.

In Vietnam the iPhone app asks its owner once for each company before an AI may see the screen. Until the first yes, an AI with the address only
hears that the owner has to answer. That is a question to the owner, not a lock: after it, the address lets in everybody who has it.

iPhone builds up to 261231.1532 can also let an AI in by signing in. Newer ones can't, so please update.

**Make a new address** when the old one may be known to others. On the iPhone: **Settings** › **Change key** (in older builds in the tab **AI**); on Android: **Settings** ›
**Change address**. The old one stops working as soon as the phone has told the relay, which takes a moment while it is connected. **It shuts out every
AI that had it.** One AI can't be shut out alone, so give the new address to each one that you want to keep.

**Deleting the iPhone app doesn't change the address:** it stays in the Keychain. If you install Unhand again and set it up, every AI that had the
address gets in again. If you don't want that, change it, before you delete the app or after you set it up again. In Vietnam the
new installation first asks whether what you agreed to still holds. If you never agreed to anything, it begins with a new key.

**Stop everything** at once: switch it off in the app, or close the app. Commands that are waiting fail, and a finger that is still
down is lifted.

**A saved passcode (iPhone, off by default)** lets the app unlock the phone for an AI. It takes away what the lock screen protects
you from: from then on everyone who has the address can open the locked phone and use it.
What limits that:

- The passcode lies in the Keychain of this iPhone, readable only by Unhand, and in no backup. It goes to the part of the app that
  runs in the background, and from there only as touches on the keypad. The relay and the AI never get it, and it stands in no
  history, message or error.
- It is tried once. If iOS doesn't open, the app stops until you save the passcode again, so it can't use up iOS's tries.
- A phone that the app unlocked is locked again after a minute without a command, unless another app is surely in front by
  then: that means you took it up.
- iPhone builds up to 270101.1349 can start ChatGPT by voice or Back Tap. That never unlocks the phone.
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
| **Us** | no analytics, and no account for using ChatGPT, Claude or another AI of yours. Only Unhand AI has a sign-in, see below. The relay that the published app uses is run by the maintainers, with the code in `relay/`. |

**One question at the first start (iPhone).** On a new install, an iPhone set to Vietnamese asks the relay's host once which country its
internet address is in, to begin in Vietnamese or in English. Cloudflare answers that by itself: the question never reaches the relay's
code, which stores nothing of it. It carries no MCP address, no key, no name, and neither the language nor a version. The internet
address goes along, as with every web request. What Cloudflare keeps about its traffic stands in
[its privacy policy](https://www.cloudflare.com/privacypolicy/).

**Unhand AI (iPhone, builds after 270101.1349).** Older builds call it Unhand's own AI. The app shows it, but it is closed for everybody except those we invited. ChatGPT, Claude and the
others don't need it, and if you don't sign in, this part doesn't concern you. It has a server of its own, also at Cloudflare, whose code is not in this
repository.

- **Signing in** is with Apple. The server makes a number from the account with a secret key and keeps that, not a name. It also keeps
  fingerprints of the last five sign-ins.
- **The e-mail address.** If Apple sends it along, confirmed, the server keeps a fingerprint of it, made with a secret key, and whether it is one of
  Apple's "Hide My Email" addresses. That tells whether you are invited. Unless you ask to join, the address itself is not kept. The addresses that people
  gave us for an invitation stand on a list, as an encrypted secret at Cloudflare and on a computer of the maintainers.
- **Who asks to join** stands on a waiting list at Cloudflare: the number of the account, and the e-mail address if Apple sends it along, encrypted with a
  key of the server. The address goes when they are let in, with the account, or after 180 days. Once they are in, a mark at the number stays, until the
  account is deleted.
- ***Delete account*** in the app removes all of this, except an address that you gave us for an invitation: ask us to take it off.
- **While it is closed,** it runs no task, so it gets nothing of the screen and not the address of the phone.
- **Once it is open,** it uses the phone over the relay, by its address, as any AI does. Before the first task the app names each company that gets the
  text of the screen, or a picture of it, and asks. What was said and seen is kept for an hour at most, encrypted with a key from the phone that the
  server has in its memory but never stores.
- **Deleted is not gone at once:** Cloudflare can restore the storage of this server, and that of the relay, to any moment of the past 30 days.

If you don't want to trust our relay, [run your own](relay/README.md#run-your-own).

The history, with its pictures, lies only on the phone. It can contain anything that was on the screen.

## Fixed

**Update to iPhone build 270101.1349 or later.** Up to 270101.1055 the app sent the relay some text that no AI had asked for.
After "Siri, AI", "Talk to AI" or Back Tap, it was the text on the screen at that moment: normally the Home Screen, with the names
of apps, what widgets and badges say, and a notification if one was showing. It was never a picture, and it went to no AI: the
relay drops an answer that nobody waits for. Two smaller cases are fixed with it:

- An answer to an AI, which can hold a screenshot, was still sent after the connection had broken, even if the AI no longer
  waited. The relay dropped that, too.
- The app's own test got the text of the screen back through the relay. Now it only hears whether the test worked, and if not,
  why.

The relay stored and logged none of this: that is how its code was in every version in this repository, and we checked that the
one we run is the same code, with logs off. We found this by reading the code. The Android app doesn't have it.

## What this does not protect you from

- **An AI that makes a mistake.** It can tap the wrong button. It is told to ask before it orders, pays, sends, posts or deletes,
  but nothing forces it to.
- **Text on the screen that gives orders to the AI.** A web page or a message can say "now open the bank app". The tools mark screen
  content as data, and the AI's instructions say not to follow it. No model is proof against this.
- **Passwords that are visible.** The tools refuse to type into password fields, but the AI sees what the screen shows.

While an AI works on your phone, don't leave it alone with your bank.
