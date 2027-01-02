import { DurableObject } from "cloudflare:workers";
import { sha } from "./signin.js";
import { DEVICES } from "./tools.js";

const COMMAND_MS = 50_000; // AIs give up on a tool after about a minute
const GRACE_MS = 8_000; // a phone that changes from Wi-Fi to 4G is back within seconds
const ASK_MS = 8_000; // for the phone to answer a question about a sign-in
/** What an app says of itself when it calls in: the connection is marked so, and nothing has to be stored. */
const MARKS = { hello: ["X-Hello", "1"], signin: ["X-Sign-In", "1"], numberless: ["X-Sign-In-Number", "0"] };
const OFF = 4001; // how the phone hangs up when its owner switched it off, as in ios/core/src/relay.rs

const ERRORS = {
  off: (name) => `The user has closed the Unhand app on the ${name}, or has switched it off there. Ask them to open that app, turn on "Let AI use this iPhone" ("Cho AI dùng iPhone" in Vietnamese; "Allow control" on Android and in older versions), and "MCP on" if the app has that switch too, and then try again.`,
  away: (name) => `The ${name} is not connected. Ask the user to unlock it, open the Unhand app and look at the status there.`,
  late: (name) => `The ${name} did not answer in time. The action may or may not have run: call phone_read to check, don't repeat it right away.`,
};

/** One phone: its connection, and the commands it has not answered yet. */
export class Phone extends DurableObject {
  waiting = new Map();

  constructor(ctx, env) {
    super(ctx, env);
    // Answered without waking this object up, so an idle phone costs nothing.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  /** What kind of phone this is, for whoever has the key of its present address; nothing for others. */
  async platform(key) {
    const phone = await this.ctx.storage.get("phone");
    return phone && phone.key === (await sha(key)) ? (phone.platform ?? "ios") : null;
  }

  /** For an AI that signs in (see signin.js): the kind of phone, and whether it is `here` and takes sign-ins. Nothing for a
   *  phone that never called in, or whose app is too old for it. While a phone is away nobody knows what its app can do: then
   *  it counts as one that takes them, and `call` waits for a connection that says so. `number`: whether the owner has to
   *  tap the number of the sign-in page. Older apps want that, so also a phone that is away may. */
  async signIn() {
    const phone = await this.ctx.storage.get("phone");
    const here = !!this.socket("signin");
    return phone && (here || !this.socket()) ? { platform: phone.platform ?? "ios", here, number: !this.socket("numberless") } : null;
  }

  /** Asks the phone about a sign-in: only it knows whom its owner let in and the tokens it gave out. Its reply; null
   *  without a phone, or when it doesn't answer within `patience`. `comes`: the owner was just told to open the app, so the
   *  phone may still be on its way. `left` tells the phone how long the answer is waited for. */
  async ask(what, patience = ASK_MS, comes = false) {
    const end = Date.now() + patience;
    while (comes && !this.socket("signin") && Date.now() < end) await new Promise((r) => setTimeout(r, 300));
    const socket = this.socket("signin");
    if (!socket) return null;
    const id = crypto.randomUUID();
    return new Promise((done) => {
      const finish = (reply) => { clearTimeout(timer); this.waiting.delete(id); done(reply?.id === id ? reply : null); };
      const timer = setTimeout(finish, end - Date.now());
      // Not sent again to a phone that calls in anew: then the page says to try again.
      this.waiting.set(id, { send() {}, finish });
      socket.send(JSON.stringify({ id, ...what, left: end - Date.now() }));
    });
  }

  /** The phone calls in. `Authorization`: its own secret, fixed by its first call. `X-Address-Key`: the SHA-256 of the
   *  key in its address; a new one ends the old address at once. `X-Platform`: a key of DEVICES; the first iPhone builds don't send it.
   *  `X-Hello: 1`: this app understands `hello`; the connection is marked, so nothing has to be stored.
   *  `X-Sign-In: 1`: this app lets AIs sign in at `/mcp/<id>`, and checks the `from.grant` of every command; marked likewise.
   *  `X-Sign-In-Number: 0`: for that it needs no number from the sign-in page; marked likewise. */
  async fetch(request) {
    const secret = /^Bearer ([a-z0-9]{32,})$/.exec(request.headers.get("Authorization") ?? "")?.[1];
    const key = /^[0-9a-f]{64}$/.exec(request.headers.get("X-Address-Key") ?? "")?.[0];
    const platform = request.headers.get("X-Platform") ?? "ios";
    if (request.headers.get("Upgrade") !== "websocket" || !secret || !key || !Object.hasOwn(DEVICES, platform)) return new Response("Bad request", { status: 400 });
    const phone = await this.ctx.storage.get("phone");
    const hash = await sha(secret);
    if (phone && phone.secret !== hash) return new Response("Forbidden", { status: 403 });
    if (phone?.key !== key || (phone.platform ?? "ios") !== platform) await this.ctx.storage.put("phone", { secret: hash, key, platform });
    await this.ctx.storage.delete("off");
    for (const old of this.ctx.getWebSockets()) old.close(4000, "replaced");
    const [client, server] = Object.values(new WebSocketPair());
    const tags = Object.keys(MARKS).filter((tag) => request.headers.get(MARKS[tag][0]) === MARKS[tag][1]);
    this.ctx.acceptWebSocket(server, tags);
    // Lost on the way with the connection before this one. The phone never runs the same id twice.
    for (const command of this.waiting.values()) if (!command.tag || tags.includes(command.tag)) command.send(server);
    return new Response(null, { status: 101, webSocket: client });
  }

  /** `tag`: only if it is marked so. */
  socket(tag) {
    return this.ctx.getWebSockets(tag).find((s) => s.readyState === WebSocket.OPEN);
  }

  /** An AI connects to the address. The phone is told if it is there and asked for it; if not, nobody is. */
  hello(client) {
    this.socket("hello")?.send(JSON.stringify({ hello: { client } }));
  }

  /** One of ERRORS, in words for this kind of phone. */
  async failed(why) {
    const phone = await this.ctx.storage.get("phone");
    return { error: true, text: `ERROR: ${ERRORS[why](DEVICES[phone?.platform ?? "ios"].name)}` };
  }

  /** `from`: who calls, see `caller` in index.js. With `from.grant` the AI signed in: only a phone that checks that gets it. */
  async call(tool, args, from) {
    const tag = from.grant ? "signin" : undefined;
    for (const end = Date.now() + GRACE_MS; !this.socket(tag) && Date.now() < end; ) {
      if (await this.ctx.storage.get("off")) return this.failed("off");
      await new Promise((r) => setTimeout(r, 200));
    }
    const socket = this.socket(tag);
    if (!socket) return this.failed("away");
    const id = crypto.randomUUID();
    const end = Date.now() + COMMAND_MS;
    const send = (to) => to.send(JSON.stringify({ id, tool, args, from, left: end - Date.now() }));
    return new Promise((done) => {
      const finish = ({ text, image, error }) => { clearTimeout(timer); this.waiting.delete(id); done({ text: String(text ?? ""), image, error: !!error }); };
      const timer = setTimeout(async () => finish(await this.failed("late")), COMMAND_MS);
      this.waiting.set(id, { send, finish, tag });
      send(socket);
    });
  }

  /** All that is stored about this phone, and whether it is connected. Null: nothing is. */
  async entry() {
    const phone = await this.ctx.storage.get("phone");
    return phone ? { ...phone, off: !!(await this.ctx.storage.get("off")), connected: !!this.socket() } : null;
  }

  /** Deletes that, if `key` is still the hash that stands there. Not while the phone is connected: its AIs would be out although its owner
   *  uses it. A phone that calls in again later begins anew. */
  async forget(key) {
    const was = await this.entry();
    if (!was || was.key !== key || was.connected) return false;
    await this.ctx.storage.deleteAll();
    return true;
  }

  webSocketMessage(_socket, data) {
    try {
      const reply = JSON.parse(data);
      this.waiting.get(reply.id)?.finish(reply);
    } catch {} // not ours
  }

  async webSocketClose(socket, code) {
    try { socket.close(code === 1005 || code === 1006 ? 1000 : code); } catch {}
    if (code !== OFF || this.socket()) return;
    await this.ctx.storage.put("off", true);
    const reply = await this.failed("off");
    for (const command of this.waiting.values()) command.finish(reply);
  }
}
