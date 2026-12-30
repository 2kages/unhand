# The relay

A small Cloudflare Worker between an AI and a phone. The AI calls it over MCP, the phone holds a WebSocket open to it, and
it passes commands and answers on. One Durable Object per phone. The protocol: [`docs/protocol.md`](../docs/protocol.md).

| File | |
|---|---|
| `src/index.js` | the addresses, and who is calling |
| `src/phone.js` | one phone: its connection, and the commands it has not answered yet |
| `src/tools.js` | the MCP tools and what the AI is told, in words for an iPhone or an Android phone |
| `test.mjs` | tests with pretended phones |
| `src/signin.js` | a trial: AIs sign in (OAuth) at `/mcp/<id>`; the phone decides, and nothing is stored here. See [the protocol](../docs/protocol.md#signing-in-a-trial) |
| `pretend.mjs`, `test-signin.mjs` | a pretended phone that takes sign-ins, and the tests for it |

It stores four things per phone: the SHA-256 of the phone's secret, the SHA-256 of the key in its address, its platform, and
whether its owner switched it off. Commands, screen contents and pictures pass through its memory and are not stored.
Logs are switched off in `wrangler.toml`, because the addresses in them would be keys. Please keep it that way.

## Run your own

You need a Cloudflare account and Node 22 or later.

```sh
npm ci
npx wrangler@4 login
npx wrangler@4 deploy
```

It prints your address, such as `https://unhand-relay.<you>.workers.dev`. Test it there with pretended phones
(right after a deploy, wait a minute first, as the old version may still answer):

```sh
node test.mjs https://unhand-relay.<you>.workers.dev
```

**A domain of your own:** it has to be on the same Cloudflare account. Put it in `wrangler.toml` and deploy again:

```toml
routes = [{ pattern = "phone.example.com", custom_domain = true }]
```

**Point the app to it:** the relay is built into the app, there is no setting for it, so build the app yourself.

- iPhone: set `RELAY_HOST` as [`ios/README.md`](../ios/README.md) describes, without `https://`.
- Android: `./gradlew assembleDebug -Prelay=https://phone.example.com`, see [`android/README.md`](../android/README.md).

Don't rename the Worker or the class `Phone` once phones use it: what is stored about them hangs on both names, and every
phone's address would stop working until its app calls in again.

## Protocol note: `hello`

A phone that sends the header `X-Hello: 1` with its WebSocket call is told when an AI connects to its address, that is, when an MCP
client sends `initialize`:

```json
{ "hello": { "client": "Claude" } }
```

- `client` is `ChatGPT`, `Claude`, `Gemini`, `Codex`, `Antigravity`, or the name the client gives itself, up to 40 characters. It is
  only what the client says.
- There is no `id` and no `tool`, and nothing to answer. Without the header the phone never gets this message.
- It can come many times: clients say hello again whenever they reconnect.
- It is not stored and not repeated. If the phone is not connected at that moment, it never hears of it.

An app must not depend on it: a relay that somebody runs may be older and never send it, and it can get lost. So keep a button such as
"I've added it" next to it.

Not known yet: whether ChatGPT says hello when the connector is added, or only when it is first used.

## Work on it

```sh
npm ci
npm run dev        # in one terminal: the relay on http://localhost:8787
npm test           # in another; about a minute, as one test waits out the real time limit
```
