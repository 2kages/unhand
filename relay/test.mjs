// Tests the relay with a phone that is only pretended: node test.mjs [https://host]
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";

const BASE = process.argv[2] ?? "http://localhost:8787";
// Always the same made-up phone, so that tests leave only one behind.
const id = "testphone00000000000", secret = "s".repeat(40);
const key = (c) => c.repeat(32);
const sha = (s) => createHash("sha256").update(s).digest("hex");
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function phone({ addressKey, as = secret, answer }) {
  const socket = new WebSocket(`${BASE.replace("http", "ws")}/phone/${id}`, { headers: { Authorization: `Bearer ${as}`, "X-Address-Key": sha(addressKey) } });
  const seen = [];
  socket.addEventListener("message", ({ data }) => {
    seen.push(data);
    if (data !== "pong") answer?.(JSON.parse(data), (reply) => socket.send(JSON.stringify(reply)), socket);
  });
  await new Promise((ok, bad) => { socket.addEventListener("open", ok); socket.addEventListener("error", () => bad(new Error("refused"))); });
  return { socket, seen };
}
async function ai(addressKey) {
  const client = new Client({ name: "test", version: "1" });
  await client.connect(new StreamableHTTPClientTransport(new URL(`${BASE}/mcp/${id}${addressKey}`)));
  return client;
}
const status = async (path, init) => (await fetch(BASE + path, init)).status;
const post = { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream" }, body: '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' };
const step = (name) => console.log(`ok  ${name}`);

const echo = ({ id, tool, args, left }, send) => send({ id, text: `${tool} ${JSON.stringify(args)} ${left > 40_000}`, image: tool === "phone_screenshot" ? "/9j/" : null, error: false });
const callers = [];
const first = await phone({ addressKey: key("a"), answer: (c, send) => { callers.push(c.from); echo(c, send); } });

assert.deepEqual(await Promise.all([status("/"), status(`/mcp/${id}${key("z")}`, post), status(`/mcp/${"n".repeat(20)}${key("a")}`, post), status("/.well-known/oauth-protected-resource"),
  status(`/.well-known/oauth-protected-resource/mcp/${id}${key("a")}`), status(`/mcp/${id}${key("a")}`), status(`/mcp/${id}${key("a")}`, { method: "DELETE" }), status(`/phone/${id}`), status(`/mcp/${id}${key("a")}`, post)]),
  [404, 404, 404, 404, 404, 405, 405, 400, 200]);
step("only the right address answers, and nothing asks for a sign-in");

const client = await ai(key("a"));
const { tools } = await client.listTools();
assert.deepEqual(tools.map((t) => t.name).sort(), ["phone_apps", "phone_button", "phone_clipboard", "phone_close", "phone_open", "phone_read", "phone_screenshot", "phone_touch", "phone_type", "phone_wait"]);
assert.ok(tools.every((t) => t.title && t.description && t.annotations && t.inputSchema.properties.why) && client.getInstructions());
step("ten tools, with instructions");

assert.deepEqual((await client.callTool({ name: "phone_touch", arguments: { action: "tap", el: 3 } })).content, [{ type: "text", text: 'phone_touch {"action":"tap","el":3} true' }]);
const shot = await client.callTool({ name: "phone_screenshot", arguments: {} });
assert.deepEqual(shot.content[1], { type: "image", data: "/9j/", mimeType: "image/jpeg" });
assert.equal((await client.callTool({ name: "phone_touch", arguments: { action: "dance" } })).isError, true);
step("a command reaches the phone, text and picture come back, a wrong one is refused");

callers.length = 0;
const other = await ai(key("a"));
for (const [who, _meta] of [[client], [client], [other], [client, { "openai/session": "v1/abc" }], [other, { "openai/session": "v1/abc" }]]) await who.callTool({ name: "phone_read", arguments: {}, _meta });
const bare = { ...post, headers: { ...post.headers, "User-Agent": "Claude-User/1.0" }, body: '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"phone_read","arguments":{}}}' };
await status(`/mcp/${id}${key("a")}`, bare);
const [a, b, c, d, e, f] = callers;
assert.ok(a.client === "test" && !a.lasting && a.session === b.session && a.session !== c.session);
assert.deepEqual([d, e, f], [...Array(2).fill({ client: "ChatGPT", session: "v1/abc", lasting: true }), { client: "Claude", session: "Claude-User", lasting: false }]);
step("the phone hears who calls and in which conversation");

const many = await Promise.all(Array.from({ length: 8 }, (_, i) => client.callTool({ name: "phone_type", arguments: { text: `n${i}` } })));
assert.ok(many.every((r, i) => r.content[0].text.includes(`"n${i}"`)));
step("answers go to the call they belong to");

first.socket.send("ping");
await wait(500);
assert.equal(first.seen.at(-1), "pong");
step("ping is answered");

await assert.rejects(phone({ addressKey: key("a"), as: "x".repeat(40) }));
step("another device can't take over the phone's place");

// The connection breaks while a command is on its way: the next one gets the same command again.
let ids = [];
const lossy = await phone({ addressKey: key("a"), answer: (c, _send, socket) => { ids.push(c.id); socket.close(); } });
const call = client.callTool({ name: "phone_read", arguments: {} });
await wait(1000);
const second = await phone({ addressKey: key("a"), answer: (c, send) => { ids.push(c.id); echo(c, send); } });
assert.match((await call).content[0].text, /^phone_read/);
assert.ok(ids.length === 2 && ids[0] === ids[1]);
assert.notEqual(lossy.socket.readyState, WebSocket.OPEN);
step("a command outlives a broken connection, under the same id");

second.socket.close();
await wait(300);
const late = client.callTool({ name: "phone_read", arguments: {} });
await wait(2000);
const third = await phone({ addressKey: key("a"), answer: echo });
assert.equal((await late).isError, false);
step("a call waits for a phone that is just coming back");

third.socket.close();
const away = await client.callTool({ name: "phone_read", arguments: {} });
assert.ok(away.isError && away.content[0].text.includes("chưa kết nối"));
assert.equal((await client.listTools()).tools.length, 10);
step("without a phone: says so, and still lists the tools");

const silent = await phone({ addressKey: key("a") });
const cut = client.callTool({ name: "phone_read", arguments: {} });
await wait(1000);
silent.socket.close(4001, "off");
const start = Date.now();
for (const refused of [await cut, await client.callTool({ name: "phone_read", arguments: {} })]) assert.ok(refused.isError && refused.content[0].text.includes("đang tắt"));
assert.ok(Date.now() - start < 4000);
assert.equal((await client.listTools()).tools.length, 10);
const back = await phone({ addressKey: key("a"), answer: echo });
assert.equal((await client.callTool({ name: "phone_read", arguments: {} })).isError, false);
back.socket.close();
step("switched off: refused at once, tools stay listed; switched on: works again");

const fourth = await phone({ addressKey: key("b"), answer: echo });
assert.equal(await status(`/mcp/${id}${key("a")}`, post), 404);
assert.equal((await (await ai(key("b"))).callTool({ name: "phone_read", arguments: {} })).isError, false);
fourth.socket.close();
step("a new address ends the old one");
process.exit(0);
