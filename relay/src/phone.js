import { DurableObject } from "cloudflare:workers";
import { DEVICES } from "./tools.js";

const COMMAND_MS = 50_000; // AIs give up on a tool after about a minute
const GRACE_MS = 8_000; // a phone that changes from Wi-Fi to 4G is back within seconds
const OFF = 4001; // how the phone hangs up when its owner switched it off, as in ios/core/src/relay.rs

const sha = async (text) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, "0")).join("");
const ERRORS = {
  off: (name) => `The user has closed the PhoneConnector app on the ${name}, or has switched it off there. Ask them to open that app, turn on both switches, "Allow control" and "MCP on", and then try again.`,
  away: (name) => `The ${name} is not connected. Ask the user to unlock it, open the PhoneConnector app and look at the status there.`,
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

  /** The phone calls in. `Authorization`: its own secret, fixed by its first call. `X-Address-Key`: the SHA-256 of the
   *  key in its address; a new one ends the old address at once. `X-Platform`: a key of DEVICES; the first iPhone builds don't send it.
   *  `X-Hello: 1`: this app understands `hello`; the connection is marked, so nothing has to be stored. */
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
    this.ctx.acceptWebSocket(server, request.headers.get("X-Hello") === "1" ? ["hello"] : []);
    // Lost on the way with the connection before this one. The phone never runs the same id twice.
    for (const command of this.waiting.values()) command.send(server);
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

  /** `from`: who calls, see `caller` in index.js. */
  async call(tool, args, from) {
    for (const end = Date.now() + GRACE_MS; !this.socket() && Date.now() < end; ) {
      if (await this.ctx.storage.get("off")) return this.failed("off");
      await new Promise((r) => setTimeout(r, 200));
    }
    const socket = this.socket();
    if (!socket) return this.failed("away");
    const id = crypto.randomUUID();
    const end = Date.now() + COMMAND_MS;
    const send = (to) => to.send(JSON.stringify({ id, tool, args, from, left: end - Date.now() }));
    return new Promise((done) => {
      const finish = (reply) => { clearTimeout(timer); this.waiting.delete(id); done(reply); };
      const timer = setTimeout(async () => finish(await this.failed("late")), COMMAND_MS);
      this.waiting.set(id, { send, finish });
      send(socket);
    });
  }

  webSocketMessage(_socket, data) {
    try {
      const { id, text, image, error } = JSON.parse(data);
      this.waiting.get(id)?.finish({ text: String(text ?? ""), image, error: !!error });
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
