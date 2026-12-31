// A pretended phone that lets AIs sign in, the way the apps are meant to. To try a real AI with it:
//   node pretend.mjs [https://host] [id]      (an id of 20: an app from before 31 December 2026, with a key of 32)
// `SignIns` is the pattern for the apps: everything about who may use the phone is kept there, on the phone. The relay keeps none of it.
import { createHash, randomInt } from "node:crypto";
import { createInterface } from "node:readline";
import { pathToFileURL } from "node:url";

const sha = (text, how = "hex") => createHash("sha256").update(text).digest(how);
const random = (length) => Array.from({ length }, () => "abcdefghijklmnopqrstuvwxyz0123456789"[randomInt(36)]).join("");
const CODE_MS = 60_000; // from the owner's tap until the AI has fetched its token

export class SignIns {
  /** The AI that waits for the owner's answer: `{ client, number }`. The app shows it when it is opened. One at a time. */
  asking = null;
  /** SHA-256 of a code → who asked, until when it is good, and the grant it was traded for. */
  codes = new Map();
  /** SHA-256 of a token → who has it. This is the list the owner sees, and takes from. */
  grants = new Map();

  /** The owner taps a number: the app shows the one from the sign-in page among others. The right one lets that AI in;
   *  any other, or nothing in time, lets nobody in. */
  tap(number) {
    const { client, redirect, challenge, until, done } = this.asking ?? {};
    if (!done) return;
    if (number !== this.asking.number || Date.now() > until) return done({ error: true });
    const made = random(40);
    this.codes.set(sha(made), { client, redirect, challenge, until: Date.now() + CODE_MS });
    done({ code: made });
  }

  /** The reply to a question of the relay (`auth`), without its `id`. For `approve` it comes when the owner has tapped. */
  answer({ auth, number, client, redirect, challenge, code, verifier, grant, left }) {
    const now = Date.now();
    for (const [key, entry] of this.codes) if (entry.until < now) this.codes.delete(key);
    if (auth === "check") return { ok: this.grants.has(grant) };
    if (auth === "approve") {
      // A newer request takes the place of the one before.
      this.asking?.done({ error: true });
      return new Promise((answer) => {
        const done = (reply) => { this.asking = null; answer(reply); };
        this.asking = { client, redirect, challenge, number, until: now + left, done };
        this.asks?.(this.asking);
      });
    }
    if (auth === "token") {
      const entry = this.codes.get(sha(String(code)));
      if (!entry) return { error: true };
      // A code is good once. Whoever comes with it again may have stolen it, so the first one loses the token too.
      if (entry.grant) return this.grants.delete(entry.grant), { error: true };
      if (entry.client.id !== client || entry.redirect !== redirect || sha(String(verifier), "base64url") !== entry.challenge) return this.codes.delete(sha(String(code))), { error: true };
      const token = random(40);
      entry.grant = sha(token);
      this.grants.set(entry.grant, { client: entry.client, since: now });
      return { token };
    }
    return { error: true };
  }

  /** Who a command comes from; nothing: it must not run. Without `grant` it came by the address with the key, which the relay checked. */
  who(from) {
    return from.grant ? this.grants.get(from.grant)?.client : { name: from.client };
  }
}

/** Calls in as a phone. `run(command, who)`: the reply to a command of an AI that may use the phone. */
export async function pretend({ base, id, secret, key, platform, signIns = new SignIns(), signIn = true, run }) {
  const headers = { Authorization: `Bearer ${secret}`, "X-Address-Key": sha(key), ...(platform && { "X-Platform": platform }), ...(signIn && { "X-Sign-In": "1" }) };
  const socket = new WebSocket(`${base.replace("http", "ws")}/phone/${id}`, { headers });
  const asked = [];
  socket.addEventListener("message", ({ data }) => {
    if (data === "pong") return;
    const message = JSON.parse(data);
    asked.push(message);
    const send = (reply) => socket.send(JSON.stringify({ id: message.id, ...reply }));
    if (message.auth) return Promise.resolve(signIns.answer(message)).then(send);
    if (!message.tool) return;
    const who = signIns.who(message.from);
    send(who ? run(message, who) : { error: true, text: "ERROR: This AI may no longer use the phone: its owner took that away in the Unhand app. Tell the user so." });
  });
  await new Promise((ok, bad) => { socket.addEventListener("open", ok); socket.addEventListener("error", () => bad(new Error("refused"))); });
  return { socket, signIns, asked };
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const base = process.argv[2] ?? "http://localhost:8787";
  const id = process.argv[3] ?? random(10);
  const signIns = new SignIns();
  const number = randomInt(1000, 9999);
  const keys = createInterface({ input: process.stdin });
  signIns.asks = ({ client, number }) => {
    console.log(`\n${client.name} (${client.host}${client.sure ? "" : ", not checked"}) wants to use this phone. Its page shows ${number}.\nEnter: tap ${number}. Any other number: tap that one. n: say no.`);
  };
  keys.on("line", (line) => signIns.tap(line.trim() || signIns.asking?.number));
  const { socket } = await pretend({ base, id, secret: sha(`pretended ${id}`).slice(0, 40), key: random(id.length === 20 ? 32 : 16), signIns, run: ({ tool, args }, who) => {
    console.log(`${new Date().toISOString().slice(11, 19)}  ${who.name} (${who.host}${who.sure ? "" : ", not checked"})  ${tool} ${JSON.stringify(args)}`);
    return { error: false, image: null, text: `App: Settings · screen 585x1266\n[0] Text "Pretended phone"\n[1] Text "Lucky number ${number}"\n[2] Button "General"\n(${tool} was called by ${who.name})` };
  } });
  console.log(`a pretended phone is connected. The address for the AI:\n  ${base}/mcp/${id}`);
  setInterval(() => socket.send("ping"), 20_000);
  socket.addEventListener("close", ({ code }) => { console.log(`the relay hung up (${code})`); process.exit(1); });
}
