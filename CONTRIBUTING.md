# Contributing

Bug reports, fixes and translations are welcome. For anything larger, open an issue first, so that nobody builds something that
won't be taken in.

## Where things are

| Folder | What | Build and test |
|---|---|---|
| `relay/` | the Cloudflare Worker between AI and phone | `npm ci`, `npm run dev` in one terminal, `npm test` in another |
| `ios/core/` | the Rust core of the iPhone app | `cargo test` on a Mac |
| `ios/` | the iPhone app (SwiftUI) and its tunnel | [`ios/README.md`](ios/README.md) |
| `android/` | the Android app | [`android/README.md`](android/README.md) |
| `docs/protocol.md` | what phone and relay say to each other | |
| `docs/clients.md` | which AI works, how to add the phone to it, and what is proven | |
| `design/` | the design, and every text of the apps: change them here, not in the apps | [`design/DESIGN.md`](design/DESIGN.md) |
| `site/` | the website | [`site/README.md`](site/README.md) |

The tests need no phone. If you changed what happens on a phone, try it on a real one and say in the pull request which model
and system version.

## Rules

- **Least code that does the job.** No new services, accounts or analytics.
- **Phones in the field keep working.** People update late: the relay must go on serving older apps. A change of the protocol belongs
  in `docs/protocol.md`, in the relay's tests, and in both apps.
- **The relay writes no logs and stores nothing new.** Addresses are keys.
- **The same ten tools on both platforms.** The words the AI reads (`relay/src/tools.js`) were tuned on real use. If you change
  one, say what went wrong before.
- **English** in code, comments, docs and commit messages. The apps are in English and Vietnamese; a new text needs both.
- Never put a real MCP address, a key, a screenshot of private things, or signing files into an issue, a commit or a test.

## Commits and pull requests

- One subject per commit. The first line says what changes for the user or the reader, in up to 72 characters; the text below says why.
- Run the tests of the parts you touched. The CI runs them again.
- By sending a pull request you agree that your contribution is under the [MIT License](LICENSE). If you bring code from another
  project, say so and add it to [`NOTICE.md`](NOTICE.md). Code under the GPL can't be taken in.

Everybody here follows the [code of conduct](CODE_OF_CONDUCT.md).
