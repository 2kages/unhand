import { DurableObject } from "cloudflare:workers";

const COMMAND_MS = 50_000; // AIs give up on a tool after about a minute
const GRACE_MS = 8_000; // a phone that changes from Wi-Fi to 4G is back within seconds
const OFF = 4001; // how the phone hangs up when its owner switched it off, as in ios/core/src/relay.rs

const sha = async (text) =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, "0")).join("");
const failed = (text) => ({ error: true, text: `LỖI: ${text}` });
const SWITCHED_OFF = failed('Người dùng đã đóng app PhoneConnector trên iPhone, hoặc đang tắt trong đó. Nhờ họ mở app đó, bật cả hai công tắc "Cho phép điều khiển iPhone" và "Bật MCP", rồi thử lại.');

/** One phone: its connection, and the commands it has not answered yet. */
export class Phone extends DurableObject {
  waiting = new Map();

  constructor(ctx, env) {
    super(ctx, env);
    // Answered without waking this object up, so an idle phone costs nothing.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  /** Whether this is the key of the phone's present address. */
  async knows(key) {
    const phone = await this.ctx.storage.get("phone");
    return !!phone && phone.key === (await sha(key));
  }

  /** The phone calls in. `Authorization`: its own secret, fixed by its first call. `X-Address-Key`: the SHA-256 of the
   *  key in its address; a new one ends the old address at once. */
  async fetch(request) {
    const secret = /^Bearer ([a-z0-9]{32,})$/.exec(request.headers.get("Authorization") ?? "")?.[1];
    const key = /^[0-9a-f]{64}$/.exec(request.headers.get("X-Address-Key") ?? "")?.[0];
    if (request.headers.get("Upgrade") !== "websocket" || !secret || !key) return new Response("Bad request", { status: 400 });
    const phone = await this.ctx.storage.get("phone");
    const hash = await sha(secret);
    if (phone && phone.secret !== hash) return new Response("Forbidden", { status: 403 });
    if (phone?.key !== key) await this.ctx.storage.put("phone", { secret: hash, key });
    await this.ctx.storage.delete("off");
    for (const old of this.ctx.getWebSockets()) old.close(4000, "replaced");
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    // Lost on the way with the connection before this one. The phone never runs the same id twice.
    for (const command of this.waiting.values()) command.send(server);
    return new Response(null, { status: 101, webSocket: client });
  }

  socket() {
    return this.ctx.getWebSockets().find((s) => s.readyState === WebSocket.OPEN);
  }

  /** `from`: who calls, see `caller` in index.js. */
  async call(tool, args, from) {
    for (const end = Date.now() + GRACE_MS; !this.socket() && Date.now() < end; ) {
      if (await this.ctx.storage.get("off")) return SWITCHED_OFF;
      await new Promise((r) => setTimeout(r, 200));
    }
    const socket = this.socket();
    if (!socket) return failed("iPhone chưa kết nối. Nhờ người dùng mở khoá máy, mở app PhoneConnector và xem dòng trạng thái.");
    const id = crypto.randomUUID();
    const end = Date.now() + COMMAND_MS;
    const send = (to) => to.send(JSON.stringify({ id, tool, args, from, left: end - Date.now() }));
    return new Promise((done) => {
      const finish = (reply) => { clearTimeout(timer); this.waiting.delete(id); done(reply); };
      const timer = setTimeout(() => finish(failed("iPhone không trả lời kịp. Thao tác có thể đã chạy hoặc chưa: gọi phone_read để kiểm tra, đừng lặp lại ngay.")), COMMAND_MS);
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
    for (const command of this.waiting.values()) command.finish(SWITCHED_OFF);
  }
}
