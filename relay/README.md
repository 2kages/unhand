# The relay

A small Cloudflare Worker between an AI and a phone. The AI calls it over MCP, the phone holds a WebSocket open to it, and
it passes commands and answers on. One Durable Object per phone. The protocol: [`docs/protocol.md`](../docs/protocol.md).

| File | |
|---|---|
| `src/index.js` | the addresses, and who is calling |
| `src/phone.js` | one phone: its connection, and the commands it has not answered yet |
| `src/tools.js` | the MCP tools and what the AI is told, in words for an iPhone or an Android phone |
| `src/signin.js` | AIs sign in (OAuth) at `/mcp/<id>`, only for iPhone builds up to 261231.1532; the phone decides, and nothing is stored here. See [the protocol](../docs/protocol.md#signing-in) |
| `forget.mjs` | shows what is stored about one phone, and deletes it when its owner asks: see [below](#an-owner-asks-for-deletion) |
| `test.mjs` | tests with pretended phones |
| `test-forget.mjs` | tests of showing and deleting. Needs `npm i --no-save wrangler@4`, as `forget.mjs` does |
| `test-signin.mjs` | tests of signing in, with the pretended phone of `pretend.mjs`. That one also stands in for a phone when you try a real AI |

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
node test-signin.mjs https://unhand-relay.<you>.workers.dev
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

## An owner asks for deletion

An entry has no end date. `forget.mjs` shows and deletes one. It runs on your computer with your Cloudflare login; no address of the relay leads to it.

1. Ask for the **first 10 characters behind `/mcp/`** of their address (20, if 52 stand there), never for more: the rest is the key. Whoever
   has sent the whole address should change it in the app first.
2. `node forget.mjs <id>` shows the entry. Keep the hash of the key.
3. Ask them to choose *Change key* in the app (*Change address* on Android and in older iPhone builds), and then to delete the app or leave it switched off. Only the app that owns the entry can
   change its key, so a new hash is the proof that it is theirs.
4. `node forget.mjs <id> --changed <the hash from step 2>` deletes it. It refuses if the hash is still the same, or while the phone is connected.

If the app calls in again later, a new entry begins. Cloudflare can restore what was deleted for 30 days. For a Worker with another name, set `RELAY`.

## Work on it

```sh
npm ci
npm run dev        # in one terminal: the relay on http://localhost:8787
npm test           # in another; about a minute, as one test waits out the real time limit
npm i --no-save wrangler@4 && node test-forget.mjs
```
