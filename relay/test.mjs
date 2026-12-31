// Tests the relay with phones that are only pretended: node test.mjs [https://host]
// Without a host: the one that `npx wrangler dev` runs here. Takes a minute, as one test waits for a phone that never answers.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";

const BASE = process.argv[2] ?? "http://localhost:8787";
// Always the same made-up phones, so that tests leave only these behind. The first is an iPhone with an app that doesn't say so.
const id = "testphone0", droid = "testphone1", fresh = "testphone2", secret = "s".repeat(40);
const key = (c) => c.repeat(16);
const sha = (s) => createHash("sha256").update(s).digest("hex");
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

async function phone({ of = id, platform, hello, addressKey, as = secret, answer }) {
  const headers = { Authorization: `Bearer ${as}`, "X-Address-Key": sha(addressKey), ...(platform && { "X-Platform": platform }), ...(hello && { "X-Hello": hello }) };
  const socket = new WebSocket(`${BASE.replace("http", "ws")}/phone/${of}`, { headers });
  const seen = [];
  socket.addEventListener("message", ({ data }) => {
    seen.push(data);
    if (data !== "pong") answer?.(JSON.parse(data), (reply) => socket.send(JSON.stringify(reply)), socket);
  });
  await new Promise((ok, bad) => { socket.addEventListener("open", ok); socket.addEventListener("error", () => bad(new Error("refused"))); });
  return { socket, seen };
}
async function ai(addressKey, of = id, name = "test") {
  const client = new Client({ name, version: "1" });
  await client.connect(new StreamableHTTPClientTransport(new URL(`${BASE}/mcp/${of}${addressKey}`)));
  return client;
}
const status = async (path, init) => (await fetch(BASE + path, init)).status;
const post = { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream" }, body: '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' };
const step = (name) => console.log(`ok  ${name}`);

const echo = ({ id, tool, args, left }, send) => send({ id, text: `${tool} ${JSON.stringify(args)} ${left > 40_000}`, image: tool === "phone_screenshot" ? "/9j/" : null, error: false });
// What an AI is told about a phone, in one text.
const told = async (client) => JSON.stringify([client.getServerVersion().title, client.getInstructions(), (await client.listTools()).tools]);
const callers = [];
const first = await phone({ addressKey: key("a"), answer: (c, send) => { callers.push(c.from); echo(c, send); } });

assert.deepEqual(await Promise.all([status("/"), status(`/mcp/${id}${key("z")}`, post), status(`/mcp/${"n".repeat(10)}${key("a")}`, post), status("/.well-known/oauth-protected-resource"),
  status(`/.well-known/oauth-protected-resource/mcp/${id}${key("a")}`), status(`/mcp/${id}${key("a")}`), status(`/mcp/${id}${key("a")}`, { method: "DELETE" }), status(`/phone/${id}`), status(`/mcp/${id}${key("a")}`, post)]),
  [404, 404, 404, 404, 404, 405, 405, 400, 200]);
step("only the right address answers, and nothing asks for a sign-in");

const client = await ai(key("a"));
const { tools } = await client.listTools();
assert.deepEqual(tools.map((t) => t.name).sort(), ["phone_apps", "phone_button", "phone_clipboard", "phone_close", "phone_open", "phone_read", "phone_screenshot", "phone_touch", "phone_type", "phone_wait"]);
assert.ok(tools.every((t) => t.title && t.description && t.annotations && t.inputSchema.properties.why) && client.getInstructions());
step("ten tools, with instructions");

const mute = await phone({ of: droid, platform: "android", addressKey: key("a") });
const android = await ai(key("a"), droid);
const [forIphone, forAndroid] = [await told(client), await told(android)];
assert.ok(/iPhone \(Unhand\).*Safari.*Control Centre/.test(forIphone) && /Fully quit/.test(forIphone) && !/Android|Quick Settings|recent apps;|protected controls/.test(forIphone));
assert.ok(/Android phone \(Unhand\).*Quick Settings/.test(forAndroid) && /recent apps;.*protected controls|protected controls.*recent apps;/.test(forAndroid) && !/iPhone|iOS|Safari|Control Centre|Fully quit/.test(forAndroid));
const shape = async (c) => (await c.listTools()).tools.map(({ name, inputSchema }) => ({ name, inputSchema }));
assert.deepEqual(await shape(android), await shape(client));
await assert.rejects(phone({ of: droid, platform: "windows", addressKey: key("a") }));
step("the same tools for an iPhone (also one that doesn't say so) and an Android phone, each in its own words");
const unanswered = android.callTool({ name: "phone_read", arguments: {} }); // the answer comes at the end

const setup = await phone({ of: fresh, hello: "1", addressKey: key("a"), answer: (c, send) => c.id && echo(c, send) });
const newcomer = await ai(key("a"), fresh, "claude-code");
await wait(300);
assert.deepEqual(setup.seen, ['{"hello":{"client":"Claude"}}']);
assert.equal((await newcomer.callTool({ name: "phone_read", arguments: {} })).isError, false);
assert.equal(setup.seen.length, 2);
step("a phone that asked for it hears once that an AI connected, and which");

const greet = (addressKey) => status(`/mcp/${fresh}${addressKey}`, { ...post, body: '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"x","version":"1"}}}' });
assert.equal(await greet(key("z")), 404);
await status(`/mcp/${fresh}${key("a")}`, post);
await wait(300);
assert.equal(setup.seen.length, 2);
step("a wrong key stays 404 and tells nobody; neither does listing the tools");

const older = await phone({ of: fresh, addressKey: key("a") });
assert.equal(await greet(key("a")), 200);
older.socket.close();
await wait(300);
const alone = Date.now();
assert.equal(await greet(key("a")), 200);
assert.ok(Date.now() - alone < 2000);
const again = await phone({ of: fresh, hello: "1", addressKey: key("a") });
await wait(300);
assert.deepEqual([older.seen, again.seen, setup.seen.length], [[], [], 2]);
again.socket.close();
step("no hello for a phone that didn't ask; without a phone it is dropped, and the AI is answered at once");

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
// The names these clients give themselves.
callers.length = 0;
for (const name of ["claude-code", "codex-mcp-client", "gemini-cli-mcp-client", "antigravity-client"]) await (await ai(key("a"), id, name)).callTool({ name: "phone_read", arguments: {} });
assert.deepEqual(callers.map((c) => c.client), ["Claude", "Codex", "Gemini", "Antigravity"]);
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
assert.ok(away.isError && /^ERROR: The iPhone is not connected/.test(away.content[0].text));
assert.equal((await client.listTools()).tools.length, 10);
step("without a phone: says so, and still lists the tools");

const silent = await phone({ addressKey: key("a") });
const cut = client.callTool({ name: "phone_read", arguments: {} });
await wait(1000);
silent.socket.close(4001, "off");
const start = Date.now();
for (const refused of [await cut, await client.callTool({ name: "phone_read", arguments: {} })]) assert.ok(refused.isError && /^ERROR: .* on the iPhone, or has switched it off/.test(refused.content[0].text));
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

// An app from before 31 December 2026 (id of 20, key of 32), and the same one updated: it keeps the start of both.
const long = "testphonelong0000000", short = long.slice(0, 10), longKey = "c".repeat(32);
const says = (text) => ({ id }, send) => send({ id, text, error: false });
const readBy = async (client) => (await client.callTool({ name: "phone_read", arguments: {} })).content[0].text;
const changed = await phone({ of: short, addressKey: key("d"), answer: says("updated") });
const before = await phone({ of: long, addressKey: longKey, answer: says("old") });
const kept = await ai(longKey, long);
assert.equal(await readBy(kept), "old");
assert.deepEqual(await Promise.all([status(`/mcp/${long}${"z".repeat(32)}`, post), status(`/mcp/${long}${key("c")}`, post), status(`/mcp/${short}${longKey}`, post), status(`/mcp/${short}${key("c")}`, post), status(`/phone/${long}`), status(`/phone/${long}0`)]), [404, 404, 404, 404, 400, 404]);
step("an app with a longer id and key works, and only with both; one that has the same start but another key gets nothing of it");
before.socket.close();
const updated = await phone({ of: short, addressKey: key("c"), answer: says("updated") });
assert.deepEqual([await readBy(kept), await readBy(await ai(key("c"), short))], ["updated", "updated"]);
assert.equal(await status(`/mcp/${long}${key("c")}${"z".repeat(16)}`, post), 200); // what was cut off no longer counts
for (const { socket } of [changed, updated]) socket.close();
step("once it is updated, whoever has the long address reaches it under the short one");

const silence = await unanswered;
assert.ok(silence.isError && /^ERROR: The Android phone did not answer in time/.test(silence.content[0].text));
step("a phone that doesn't answer: says after 50 seconds that nobody knows whether it ran");

mute.socket.close(4001, "off");
await wait(500);
assert.match((await android.callTool({ name: "phone_read", arguments: {} })).content[0].text, /on the Android phone, or has switched it off/);
const moved = await phone({ of: droid, addressKey: key("a") });
assert.match(await told(await ai(key("a"), droid)), /iPhone \(Unhand\)/);
moved.socket.close();
step("errors name the right phone, and the relay goes by what the phone said last");
process.exit(0);
