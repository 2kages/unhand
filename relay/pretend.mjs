// A pretended phone that lets AIs sign in, the way the apps are meant to. To try a real AI with it:
//   node pretend.mjs [https://host] [id]      (an id of 20: an app from before 31 December 2026, with a key of 32)
// `SignIns` is the pattern for the apps: everything about who may use the phone is kept there, on the phone. The relay keeps none of it.
import { createHash, randomInt } from "node:crypto";
import { createInterface } from "node:readline";
import { pathToFileURL } from "node:url";

const sha = (text, how = "hex") => createHash("sha256").update(text).digest(how);
const random = (length) => Array.from({ length }, () => "abcdefghijklmnopqrstuvwxyz0123456789"[randomInt(36)]).join("");
const CODE_MS = 60_000; // from the owner's yes until the AI has fetched its token
const EXPECTED_MS = 15 * 60_000; // for the AI that the owner goes to add

export class SignIns {
  /** The AI that waits for the owner's answer: `{ client }`, and `number` for an older app. The app shows it when it is opened. One at a time. */
  asking = null;
  /** The AI that the owner goes to add, `{ name, until }`: it is let in without a question. */
  expected = null;
  /** SHA-256 of a code → who asked, until when it is good, and the grant it was traded for. */
  codes = new Map();
  /** SHA-256 of a token → who has it. This is the list the owner sees, and takes from. */
  grants = new Map();

  /** The owner has chosen an AI and takes the address to add it: that one is let in without a question, once. Not in an older app.
   *  `name`: the relay's own for its maker, so nobody else can call itself that. Without it, for "Another AI", the first one that comes. */
  expect(name) {
    this.expected = { name, until: Date.now() + EXPECTED_MS };
  }

  expects({ name, sure }) {
    return this.expected?.until > Date.now() && (!this.expected.name || (sure && name === this.expected.name));
  }

  /** The owner allows the AI that asks, or doesn't. A no, or nothing in time, lets nobody in. */
  decide(yes) {
    const { until, done } = this.asking ?? {};
    done?.(yes && Date.now() <= until ? { code: this.code(this.asking) } : { error: true });
  }

  /** The same in an older app: it shows the number of the sign-in page among others, and only a tap on that one is a yes. */
  tap(number) {
    this.decide(number === this.asking?.number);
  }

  code({ client, redirect, challenge }) {
    const made = random(40);
    this.codes.set(sha(made), { client, redirect, challenge, until: Date.now() + CODE_MS });
    return made;
  }

  /** The reply to a question of the relay (`auth`), without its `id`. For `approve` it comes when the owner has
   *  answered, or at once if they have just gone to add an AI. */
  answer({ auth, number, client, redirect, challenge, code, verifier, grant, left }) {
    const now = Date.now();
    for (const [key, entry] of this.codes) if (entry.until < now) this.codes.delete(key);
    if (auth === "check") return { ok: this.grants.has(grant) };
    if (auth === "approve") {
      if (this.expects(client)) return { code: this.code({ client, redirect, challenge }) };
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
      this.expected = null; // the one that was expected is in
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

/** Calls in as a phone. `number`: as an older app, whose owner taps the number of the sign-in page. `run(command, who)`: the reply to a command of an AI that may use the phone. */
export async function pretend({ base, id, secret, key, platform, signIns = new SignIns(), signIn = true, number = false, run }) {
  const headers = { Authorization: `Bearer ${secret}`, "X-Address-Key": sha(key), ...(platform && { "X-Platform": platform }), ...(signIn && { "X-Sign-In": "1", ...(!number && { "X-Sign-In-Number": "0" }) }) };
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
  signIns.asks = ({ client }) => console.log(`\n${client.name} (${client.host}${client.sure ? "" : ", not checked"}) wants to use this phone. Enter: allow. n: don't.`);
  const expect = () => { signIns.expect(); console.log("The next AI that signs in within 15 minutes is let in without a question. After that: Enter for another one."); };
  keys.on("line", (line) => (signIns.asking ? signIns.decide(line.trim() !== "n") : expect()));
  const { socket } = await pretend({ base, id, secret: sha(`pretended ${id}`).slice(0, 40), key: random(id.length === 20 ? 32 : 16), signIns, run: ({ tool, args }, who) => {
    console.log(`${new Date().toISOString().slice(11, 19)}  ${who.name} (${who.host}${who.sure ? "" : ", not checked"})  ${tool} ${JSON.stringify(args)}`);
    return { error: false, image: null, text: `App: Settings · screen 585x1266\n[0] Text "Pretended phone"\n[1] Text "Lucky number ${number}"\n[2] Button "General"\n(${tool} was called by ${who.name})` };
  } });
  console.log(`a pretended phone is connected. The address for the AI:\n  ${base}/mcp/${id}`);
  expect();
  setInterval(() => socket.send("ping"), 20_000);
  socket.addEventListener("close", ({ code }) => { console.log(`the relay hung up (${code})`); process.exit(1); });
}
