// Between an AI and a phone that runs Unhand. The phone keeps a WebSocket open to here, so it needs no
// address of its own and works on any network. One Durable Object per phone.
import { WorkerEntrypoint } from "cloudflare:workers";
import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js";
import { admit, signIn } from "./signin.js";
import { phoneServer } from "./tools.js";
export { Phone } from "./phone.js";

// An address is the phone's id and a key only its owner's app knows: whoever has it can use the phone.
// Apps from before 31 December 2026 have an id of 20 and a key of 32, not 10 and 16. 26 characters or 52, so none is taken for the other.
const ADDRESS = /^\/mcp\/(?=.{26}$|.{52}$)([a-z0-9]{10}|[a-z0-9]{20})([a-z0-9]{16}|[a-z0-9]{32})$/;
// For an AI that signs in: the id alone, which is no secret. The phone decides who gets in.
const SIGNED = /^\/mcp\/([a-z0-9]{10}|[a-z0-9]{20})$/;
const PHONE = /^\/phone\/([a-z0-9]{10}|[a-z0-9]{20})$/;
const NAMES = [[/codex/i, "Codex"], [/antigravity/i, "Antigravity"], [/openai|chatgpt/i, "ChatGPT"], [/claude|anthropic/i, "Claude"], [/gemini|google/i, "Gemini"]];
const known = (client) => NAMES.find(([test]) => test.test(client))?.[1] ?? client.slice(0, 40);

export default {
  async fetch(request, env, ctx) {
    const at = new URL(request.url);
    const { pathname } = at;
    const phone = (id) => env.PHONE.get(env.PHONE.idFromName(id));
    const own = PHONE.exec(pathname);
    if (own) return phone(own[1]).fetch(request);
    const page = await signIn(request, at, phone);
    if (page) return page;
    let [, id, key] = ADDRESS.exec(pathname) ?? SIGNED.exec(pathname) ?? [];
    // An app from then that was updated calls in with the start of its id, and the start of its key. Whoever still has the long
    // address is let in there if that is the key there; if not, the app was not updated.
    if (key?.length === 32 && (await phone(id.slice(0, 10)).platform(key.slice(0, 16)))) [id, key] = [id.slice(0, 10), key.slice(0, 16)];
    const pass = id && (key ? { platform: await phone(id).platform(key) } : await admit(request, at, phone(id)));
    if (pass instanceof Response) return pass;
    const { platform, grant } = pass ?? {};
    // Also the answer for /.well-known/oauth-… of an address with a key: no sign-in there, the address is the key.
    if (!platform) return new Response("Not found", { status: 404 });
    if (request.method !== "POST") return new Response(null, { status: 405, headers: { Allow: "POST" } });
    const hello = [await request.clone().json().catch(() => null)].flat().find((m) => m?.method === "initialize");
    const server = phoneServer(platform, (tool, args, { _meta }) => phone(id).call(tool, args, { ...caller(request.headers, _meta), grant }));
    const transport = new WebStandardStreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true });
    await server.connect(transport);
    const answer = await transport.handleRequest(request);
    // The client sends this back with every call. Nothing is kept here, so the client's name goes into it.
    if (hello && answer.ok) {
      const name = String(hello.params?.clientInfo?.name ?? "AI").replace(/[^\w. -]/g, "").slice(0, 40);
      answer.headers.set("Mcp-Session-Id", `${name.replaceAll(" ", "_")}~${crypto.randomUUID()}`);
      // After the answer: the client neither waits for this nor hears if it fails.
      ctx.waitUntil(phone(id).hello(known(name)).catch(() => {}));
    }
    return answer;
  },
};

/** For whoever runs this relay, when an owner asks what is stored about their phone or wants it deleted: see forget.mjs. No address leads
 *  here, only a binding of the same Cloudflare account. */
export class Care extends WorkerEntrypoint {
  /** As JSON: an object would reach forget.mjs only as a stand-in. */
  async entry(id) { return JSON.stringify(await this.env.PHONE.get(this.env.PHONE.idFromName(id)).entry()); }
  forget(id, key) { return this.env.PHONE.get(this.env.PHONE.idFromName(id)).forget(key); }
}

/** Which conversation a call belongs to: the phone keeps its history by conversation. `lasting`: ChatGPT names the
 *  conversation itself. Others only name their connection, which may serve several, or nothing. */
function caller(headers, meta) {
  const connection = headers.get("Mcp-Session-Id")?.slice(0, 100);
  const [client] = (connection ?? headers.get("User-Agent") ?? "AI").split(/[~/]/);
  const conversation = meta?.["openai/session"];
  return {
    client: conversation ? "ChatGPT" : known(client),
    session: String(conversation ?? connection ?? client),
    lasting: !!conversation,
  };
}
