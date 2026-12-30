// Between an AI and a phone that runs Unhand. The phone keeps a WebSocket open to here, so it needs no
// address of its own and works on any network. One Durable Object per phone.
import { WebStandardStreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/webStandardStreamableHttp.js";
import { admit, signIn } from "./signin.js";
import { phoneServer } from "./tools.js";
export { Phone } from "./phone.js";

// An address is the phone's id and a key only its owner's app knows: whoever has it can use the phone.
const ADDRESS = /^\/mcp\/([a-z0-9]{20})([a-z0-9]{32})$/;
// For an AI that signs in: the id alone, which is no secret. The phone decides who gets in.
const SIGNED = /^\/mcp\/([a-z0-9]{20})$/;
const PHONE = /^\/phone\/([a-z0-9]{20})$/;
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
    const address = ADDRESS.exec(pathname) ?? SIGNED.exec(pathname);
    const pass = address && (address[2] ? { platform: await phone(address[1]).platform(address[2]) } : await admit(request, at, phone(address[1])));
    if (pass instanceof Response) return pass;
    const { platform, grant } = pass ?? {};
    // Also the answer for /.well-known/oauth-… of an address with a key: no sign-in there, the address is the key.
    if (!platform) return new Response("Not found", { status: 404 });
    if (request.method !== "POST") return new Response(null, { status: 405, headers: { Allow: "POST" } });
    const hello = [await request.clone().json().catch(() => null)].flat().find((m) => m?.method === "initialize");
    const server = phoneServer(platform, (tool, args, { _meta }) => phone(address[1]).call(tool, args, { ...caller(request.headers, _meta), grant }));
    const transport = new WebStandardStreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true });
    await server.connect(transport);
    const answer = await transport.handleRequest(request);
    // The client sends this back with every call. Nothing is kept here, so the client's name goes into it.
    if (hello && answer.ok) {
      const name = String(hello.params?.clientInfo?.name ?? "AI").replace(/[^\w. -]/g, "").slice(0, 40);
      answer.headers.set("Mcp-Session-Id", `${name.replaceAll(" ", "_")}~${crypto.randomUUID()}`);
      // After the answer: the client neither waits for this nor hears if it fails.
      ctx.waitUntil(phone(address[1]).hello(known(name)).catch(() => {}));
    }
    return answer;
  },
};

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
