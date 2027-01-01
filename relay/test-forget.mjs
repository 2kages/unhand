// Tests deleting what is stored about a phone, with a pretended one: node test-forget.mjs [https://host]
// Without a host: the relay that `npm run dev` runs here. With one, RELAY has to be the name of its Worker (see forget.mjs). Needs `npm i --no-save wrangler@4`.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";

const host = process.argv[2], BASE = host ?? "http://localhost:8787", id = "testphone9", other = "testphone8";
const sha = (s) => createHash("sha256").update(s).digest("hex"), wait = (ms) => new Promise((r) => setTimeout(r, ms));
const [first, second] = ["a".repeat(16), "b".repeat(16)];
const step = (name) => console.log(`ok  ${name}`);
const forget = (of, ...more) => execFileSync("node", ["forget.mjs", of, ...more], { encoding: "utf8", env: { ...process.env, ...(!host && { LOCAL: "1" }) } });
const body = '{"jsonrpc":"2.0","id":1,"method":"tools/list"}', headers = { "Content-Type": "application/json", Accept: "application/json, text/event-stream" };
const status = async (of, key) => (await fetch(`${BASE}/mcp/${of}${key}`, { method: "POST", headers, body })).status;
async function phone(of, key, secret = "s".repeat(40)) {
  const socket = new WebSocket(`${BASE.replace("http", "ws")}/phone/${of}`, { headers: { Authorization: `Bearer ${secret}`, "X-Address-Key": sha(key) } });
  await new Promise((ok, bad) => { socket.addEventListener("open", ok); socket.addEventListener("error", () => bad(new Error("refused"))); });
  return socket;
}
const gone = async (socket, code) => { socket.close(code); await wait(1000); };

const beside = await phone(other, first);
await gone(await phone(id, first), 4001);
const shown = forget(id);
assert.ok(shown.includes(sha(first)) && /off: true/.test(shown) && /connected: false/.test(shown) && !shown.includes(first));
step("the entry is shown: hashes, never a key");

assert.match(forget(id, "--changed", sha(first)), /NOT deleted: the address has not been changed/);
assert.equal(await status(id, first), 200);
step("without a changed address nothing is deleted");

const inUse = await phone(id, second);
assert.match(forget(id, "--changed", sha(first)), /NOT deleted: the phone is connected/);
assert.equal(await status(id, second), 200);
step("a phone that is connected stays");

await gone(inUse, 1000);
assert.match(forget(id, "--changed", sha(first)), /Deleted\. Now: nothing is stored/);
assert.deepEqual([await status(id, second), await status(id, first)], [404, 404]);
assert.match(forget(id), /Nothing is stored/);
step("after that it is gone, and its address leads nowhere");

assert.ok(beside.readyState === WebSocket.OPEN && (await status(other, first)) === 200);
step("another phone stays connected, and its address works");

await gone(await phone(id, second, "t".repeat(40)), 1000);
assert.equal(await status(id, second), 200);
step("a phone that calls in again begins anew");

// Leaves nothing behind.
for (const of of [id, other]) { if (of === other) await gone(beside, 1000); assert.match(forget(of, "--changed", sha("x")), /Deleted/); }
for (const path of ["/care", "/forget", `/forget/${id}`, "/entry", `/phone/${id}/forget`]) assert.equal((await fetch(BASE + path, { method: "POST" })).status, 404);
step("no address on the web leads to it");
