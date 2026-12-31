# Security

## Report a hole

Please don't open a public issue. Use **Security › Report a vulnerability** on this repository's GitHub page; only the maintainers
see it. Say what an attacker could do and how to repeat it. Never include a working MCP address of a real phone.

Fixes go into the newest version only.

## What protects your phone

**An AI gets in one of two ways.** With the address that holds the phone's `id` and a random `key` of 16 characters (32 in older
apps), far too many to guess: whoever has that address is in. Or, in newer iPhone apps, it signs in at an address with the `id` alone,
which is no secret, and you say yes on the phone. Whoever is in can read the screen and operate the phone, as long as

- the app is running and both of its switches are on, and
- the phone is unlocked.

So treat the address with the key like a password. It stands in the settings of your AI, and that company has it too.

**Make a new address** when the old one may be known to others: in the app's menu, *Change address*. The old one stops working as
soon as the phone has told the relay, which takes a moment while it is connected. Then give the new one to your AI.

**Stop everything** at once: switch it off in the app, or close the app. Commands that are waiting fail, and a finger that is still
down is lifted.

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
