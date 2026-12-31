// Tests signing in, with pretended phones and the MCP SDK's own client: node test-signin.mjs [https://host]
// Without a host: the one that `npx wrangler dev` runs here.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { UnauthorizedError } from "@modelcontextprotocol/sdk/client/auth.js";
import { StreamableHTTPClientTransport } from "@modelcontextprotocol/sdk/client/streamableHttp.js";
import { pretend } from "./pretend.mjs";

const BASE = process.argv[2] ?? "http://localhost:8787";
// Always the same made-up phones, so that tests leave only these behind.
const id = "testsign00", other = "testsign01", secret = "s".repeat(40), key = "k".repeat(16);
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const step = (name) => console.log(`ok  ${name}`);
const b64 = (text) => Buffer.from(text).toString("base64url");
const post = (body, token) => ({ method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream", ...(token && { Authorization: `Bearer ${token}` }) }, body: JSON.stringify(body) });
const list = { jsonrpc: "2.0", id: 1, method: "tools/list" };
const read = { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: "phone_read", arguments: {} } };
const run = ({ tool }, who) => ({ text: `${tool} for ${who.name} at ${who.host}, sure: ${who.sure}`, image: null, error: false });
/** An app whose owner taps the number of the page, as long as nothing else is said. */
const phone = (more) => pretend({ base: BASE, id, secret, key, run, number: true, ...more });

/** What an AI app keeps of a sign-in. */
class Kept {
  constructor(redirect = "http://localhost:53682/callback", more) {
    Object.assign(this, { redirectUrl: redirect, clientMetadata: { client_name: "Test client", redirect_uris: [redirect], grant_types: ["authorization_code"], response_types: ["code"], token_endpoint_auth_method: "none" } }, more);
  }
  clientInformation() { return this.info; }
  saveClientInformation(info) { this.info = info; }
  tokens() { return this.kept; }
  saveTokens(tokens) { this.kept = tokens; }
  redirectToAuthorization(to) { this.sent = to; }
  saveCodeVerifier(verifier) { this.verifier = verifier; }
  codeVerifier() { return this.verifier; }
  invalidateCredentials(what) { if (what !== "client") this.kept = undefined; }
}

/** An AI adds the address: it is sent to the sign-in page. */
async function add(kept, of = id) {
  const transport = new StreamableHTTPClientTransport(new URL(`${BASE}/mcp/${of}`), { authProvider: kept });
  await assert.rejects(new Client({ name: "test", version: "1" }).connect(transport), UnauthorizedError);
  return transport;
}
/** What the sign-in page would send by itself, and the number it shows. */
function sends(html) {
  const fields = new URLSearchParams([...html.matchAll(/<input type="hidden" name="([^"]*)" value="([^"]*)">/g)].map(([, name, value]) => [name, value.replace(/&#(\d+);/g, (_, c) => String.fromCharCode(c))]));
  return { fields, number: html.match(/<p class="number">(\d\d)<\/p>/)?.[1] };
}
/** The page waits, and the owner taps on the phone: `tap(number shown)` says which. The answer is a page, or the way back to the AI. */
async function answer(page, device, tap = (number) => number) {
  const { fields, number } = sends(await page.text());
  assert.equal(fields.get("number"), number);
  const sent = fetch(`${BASE}/authorize`, { method: "POST", body: fields, redirect: "manual" });
  while (device.signIns.asking?.number !== number) await wait(50);
  device.signIns.tap(tap(number));
  return sent;
}
/** The whole way: the AI connected, and the token it got. */
async function signIn(device, kept = new Kept(), of = id) {
  const transport = await add(kept, of);
  const back = await answer(await fetch(kept.sent), device);
  assert.equal(back.status, 302);
  const landed = new URL(back.headers.get("Location"));
  assert.equal(landed.searchParams.get("iss"), BASE);
  await transport.finishAuth(landed.searchParams.get("code"));
  const client = new Client({ name: "test", version: "1" });
  await client.connect(new StreamableHTTPClientTransport(new URL(`${BASE}/mcp/${of}`), { authProvider: kept }));
  return { client, kept, token: kept.kept.access_token, code: landed.searchParams.get("code"), landed };
}
const status = async (path, init) => (await fetch(BASE + path, init)).status;

// An app that knows nothing of sign-ins.
const old = await phone({ signIn: false });
assert.deepEqual([await status(`/mcp/${id}`, post(list)), await status(`/mcp/${id}`, post(list, "t".repeat(40))), await status(`/.well-known/oauth-protected-resource/mcp/${id}`), await status(`/mcp/${id}${key}`, post(list))], [404, 404, 404, 200]);
old.socket.close();
await wait(300);
step("an app that takes no sign-ins: its address without the key is nothing, the one with the key works as before");

const device = await phone();
const unsigned = await fetch(`${BASE}/mcp/${id}`, post(list));
assert.equal(unsigned.status, 401);
assert.equal(unsigned.headers.get("WWW-Authenticate"), `Bearer resource_metadata="${BASE}/.well-known/oauth-protected-resource/mcp/${id}"`);
assert.deepEqual(await (await fetch(`${BASE}/.well-known/oauth-protected-resource/mcp/${id}`)).json(), { resource: `${BASE}/mcp/${id}`, authorization_servers: [BASE], bearer_methods_supported: ["header"], resource_name: "Unhand" });
const about = await (await fetch(`${BASE}/.well-known/oauth-authorization-server`)).json();
assert.ok(about.issuer === BASE && about.client_id_metadata_document_supported && about.registration_endpoint && about.code_challenge_methods_supported.includes("S256"));
assert.equal(await status(`/mcp/${"n".repeat(10)}`, post(list)), 404);
step("without a token the AI is told where to sign in; a phone that never called in is nothing");

const kept = new Kept();
await add(kept);
const page = await fetch(kept.sent);
const shown = await page.clone().text();
assert.ok(page.status === 200 && /Test client wants to use your iPhone/.test(shown) && /program on this computer/.test(shown) && /Open the <b>Unhand<\/b> app on your iPhone and tap this number/.test(shown));
assert.ok(!/Allow/.test(shown));
assert.ok(page.headers.get("X-Frame-Options") === "DENY" && /<script nonce="([\w-]+)">/.exec(shown)?.[1] && page.headers.get("Content-Security-Policy").includes(`script-src 'nonce-${/<script nonce="([\w-]+)">/.exec(shown)[1]}'`));
const no = await answer(page.clone(), device, () => "n");
assert.ok(no.status === 200 && /It was not allowed on your iPhone/.test(await no.clone().text()) && device.signIns.codes.size === 0);
const other_number = await answer(page.clone(), device, (number) => (number === "55" ? "56" : "55"));
assert.match(await other_number.text(), /It was not allowed on your iPhone/);
const { fields: again_fields } = sends(await no.text());
// "Try again" on that page leads to a new page, with a number of its own.
const fresh = await fetch(`${BASE}/authorize?${again_fields}`);
assert.ok(!again_fields.has("number") && fresh.status === 200 && sends(await fresh.text()).number);
const mine = sends(shown);
mine.fields.set("number", "7");
assert.equal((await fetch(`${BASE}/authorize`, { method: "POST", body: mine.fields })).status, 400);
step("the page names who asks and shows a number; a no on the phone, or a tap on another number, lets nobody in");

const first = await signIn(device);
assert.equal((await first.client.listTools()).tools.length, 10);
assert.equal((await first.client.callTool({ name: "phone_read", arguments: {} })).content[0].text, "phone_read for Test client at localhost, sure: false");
const command = device.asked.findLast((m) => m.tool);
assert.ok(/^[0-9a-f]{64}$/.test(command.from.grant) && command.from.grant === createHash("sha256").update(first.token).digest("hex") && first.kept.kept.expires_in === undefined);
// The phone made the token; the relay passes on only its hash.
assert.ok(!JSON.stringify(device.asked).includes(first.token));
step("after the tap the SDK's client signs in, lists the tools and reaches the phone, which knows who it is");

// The same code again, as a thief would: no token, and the first one is gone too.
const again = new URLSearchParams({ grant_type: "authorization_code", code: first.code, code_verifier: first.kept.verifier, client_id: first.kept.info.client_id, redirect_uri: first.kept.redirectUrl });
assert.equal(await status("/token", { method: "POST", body: again }), 400);
assert.equal(await status(`/mcp/${id}`, post(list, first.token)), 401);
await assert.rejects(first.client.listTools(), UnauthorizedError);
step("a code is good once: used twice, the token it gave is taken away");

const second = new Kept();
await add(second);
const landed = new URL((await answer(await fetch(second.sent), device)).headers.get("Location"));
const trade = (more) => status("/token", { method: "POST", body: new URLSearchParams({ grant_type: "authorization_code", code: landed.searchParams.get("code"), code_verifier: second.verifier, client_id: second.info.client_id, redirect_uri: second.redirectUrl, ...more }) });
assert.equal(await trade({ code_verifier: "x".repeat(43) }), 400);
assert.equal(await trade({}), 400);
assert.equal(await trade({ grant_type: "refresh_token" }), 400);
step("a code without the secret it was asked with is worth nothing, and is spent");

const ask = (more) => `/authorize?${new URLSearchParams({ response_type: "code", client_id: kept.info.client_id, redirect_uri: kept.redirectUrl, code_challenge: "c".repeat(43), code_challenge_method: "S256", resource: `${BASE}/mcp/${id}`, ...more })}`;
const forged = `r.${b64(JSON.stringify({ n: "ChatGPT", r: ["javascript:alert(1)"] }))}`;
const elsewhere = `r.${b64(JSON.stringify({ n: "ChatGPT", r: ["https://example.com/cb"] }))}`;
assert.deepEqual(await Promise.all([status(ask({})), status(ask({ redirect_uri: "https://example.com/cb" })), status(ask({ client_id: forged, redirect_uri: "javascript:alert(1)" })), status(ask({ code_challenge_method: "plain" })),
  status(ask({ resource: `${BASE}/mcp/${"n".repeat(10)}` })), status(ask({ resource: "" })), status(ask({ redirect_uri: "http://localhost:1/callback" })), status(ask({ redirect_uri: "http://localhost:1/other" })),
  status("/register", post({ redirect_uris: ["http://example.com/cb"] })), status("/register", post({ redirect_uris: [] })), status("/register", post({ redirect_uris: ["cursor://anysphere.cursor-mcp/oauth/callback"] }))]),
  [200, 400, 400, 400, 400, 400, 200, 400, 400, 400, 201]);
const named = await (await fetch(BASE + ask({ client_id: elsewhere, redirect_uri: "https://example.com/cb" }))).text();
assert.ok(/ChatGPT wants to use/.test(named) && /<b>example\.com<\/b>\. It calls itself that name; nobody has checked it/.test(named));
step("a code goes only where the client registered; a made-up name is shown as that, next to where the access really goes");

// The documents that Anthropic publishes for its clients, fetched by the relay when one of them asks.
const published = await fetch("https://claude.ai/oauth/mcp-oauth-client-metadata").then((r) => r.ok, () => false);
if (published) {
  const claude = { client_id: "https://claude.ai/oauth/mcp-oauth-client-metadata", redirect_uri: "https://claude.ai/api/mcp/auth_callback" };
  const asked = await fetch(BASE + ask(claude));
  const words = await asked.clone().text();
  assert.ok(asked.status === 200 && /Claude wants to use your iPhone/.test(words) && /The access goes to <b>claude\.ai<\/b>\.<\/p>/.test(words));
  const home = new URL((await answer(asked, device)).headers.get("Location"));
  assert.ok(home.href.startsWith("https://claude.ai/api/mcp/auth_callback?code=") && device.asked.findLast((m) => m.auth === "approve").client.sure);
  assert.deepEqual(await Promise.all([status(ask({ ...claude, redirect_uri: "https://example.com/cb" })), status(ask({ client_id: "https://claude.ai/oauth/claude-code-client-metadata", redirect_uri: "http://localhost:7777/callback" })),
    status(ask({ client_id: "https://claude.ai/", redirect_uri: claude.redirect_uri })), status(ask({ client_id: "http://claude.ai/oauth/mcp-oauth-client-metadata", redirect_uri: claude.redirect_uri }))]), [400, 200, 400, 400]);
  step("Claude is known by the document on claude.ai, and its code goes only to claude.ai");
} else console.log("--  claude.ai can't be reached from here: Claude's own document was not tried");

const third = await signIn(device);
device.signIns.grants.clear();
await assert.rejects(third.client.listTools(), UnauthorizedError);
assert.equal(await status(`/mcp/${id}`, post(read, third.token)), 401);
step("what the owner takes away on the phone is gone at the next call");

const fourth = await signIn(device);
const elder = await pretend({ base: BASE, id: other, secret, key, run });
assert.equal(await status(`/mcp/${other}`, post(list, fourth.token)), 401);
elder.socket.close();
// Two pages wait at once, as when somebody else asks at the same moment: the phone shows the newer one only.
const [older, newer] = [sends(await (await fetch(BASE + ask({}))).text()), sends(await (await fetch(BASE + ask({}))).text())];
const early = fetch(`${BASE}/authorize`, { method: "POST", body: older.fields, redirect: "manual" });
while (!device.signIns.asking) await wait(50);
const later = fetch(`${BASE}/authorize`, { method: "POST", body: newer.fields, redirect: "manual" });
assert.match(await (await early).text(), /It was not allowed/);
while (device.signIns.asking?.number !== newer.number) await wait(50);
device.signIns.tap(newer.number);
assert.equal((await later).status, 302);
step("a token is good for its own phone only; of two pages that wait, the phone shows one");

// The phone is away: the AI keeps its connection, as with the other address, and nothing new can be allowed.
const fifth = new Kept();
await add(fifth);
device.socket.close();
await wait(300);
assert.equal((await fourth.client.listTools()).tools.length, 10);
const away = await fourth.client.callTool({ name: "phone_read", arguments: {} });
assert.ok(away.isError && /^ERROR: The iPhone is not connected/.test(away.content[0].text));
assert.equal(await status(`/mcp/${id}`, post(list)), 401);
assert.equal(await status("/token", { method: "POST", body: new URLSearchParams({ grant_type: "authorization_code", code: `${id}.${"c".repeat(40)}` }) }), 503);
step("without the phone: the AI stays connected and hears that it is away; no code is traded");

// The page says "open the app": it waits for a phone that is not there yet. Nobody knows which app that will be, so there is a number.
const unknown = await (await fetch(fifth.sent)).text();
const opened = sends(unknown);
assert.ok(opened.number && /No numbers in the app\? Then tap <b>Allow<\/b> there, if it asks/.test(unknown));
const patient = fetch(`${BASE}/authorize`, { method: "POST", body: opened.fields, redirect: "manual" });
await wait(1500);
const woken = await phone();
while (woken.signIns.asking?.number !== opened.number) await wait(50);
assert.ok(woken.signIns.asking.client.name === "Test client" && woken.asked.find((m) => m.auth === "approve").left > 100_000);
woken.signIns.tap(opened.number);
assert.equal((await patient).status, 302);
woken.socket.close();
await wait(300);
step("a page that waits is answered by a phone whose app is only opened then");

// It comes back with an app that takes no sign-ins: a command of an AI that signed in must not reach it.
const late = fourth.client.callTool({ name: "phone_read", arguments: {} });
await wait(1000);
const downgraded = await phone({ signIn: false });
await wait(500);
assert.ok((await late).isError && !downgraded.asked.some((m) => m.tool));
assert.equal(await status(`/mcp/${id}`, post(list, fourth.token)), 404);
downgraded.socket.close();
step("a command of an AI that signed in never reaches an app that would not check it");

// An app from before 31 December 2026, with an id of 20 and a key of 32.
const longId = "testsignlong00000000";
const longer = await phone({ id: longId, key: "k".repeat(32) });
const signedIn = await signIn(longer, new Kept(), longId);
assert.match((await signedIn.client.callTool({ name: "phone_read", arguments: {} })).content[0].text, /^phone_read for Test client/);
assert.equal(await status(`/mcp/${longId}${"k".repeat(32)}`, post(list)), 200);
longer.socket.close();
step("signing in works with a longer id, too");

// A newer app: no number, and no question for the AI that its owner has just gone to add.
const newer_app = await phone({ number: false });
const sixth = new Kept();
await add(sixth);
const plain = await (await fetch(sixth.sent)).text(), words_only = plain.replace(/<style>.*?<\/style>/s, "");
assert.ok(/Test client wants to use your iPhone/.test(plain) && /Connecting to your iPhone…/.test(plain) && /Open the <b>Unhand<\/b> app on it and tap <b>Allow<\/b>, if it asks/.test(plain) && !/number/i.test(words_only));
/** The page sends itself off; the answer comes when the phone has one. */
const send = (html) => fetch(`${BASE}/authorize`, { method: "POST", body: sends(html).fields, redirect: "manual" });
const until_asked = async (of) => { while (!of.signIns.asking) await wait(50); };
const refused = send(plain);
await until_asked(newer_app);
assert.ok(!("number" in newer_app.asked.findLast((m) => m.auth === "approve")));
newer_app.signIns.decide(false);
assert.match(await (await refused).text(), /It was not allowed on your iPhone/);
const allowed = send(plain);
await until_asked(newer_app);
newer_app.signIns.decide(true);
assert.equal((await allowed).status, 302);
step("an app that needs no number: the page shows none, and the owner allows it or doesn't");

/** Signs in as far as the page's answer; nobody touches the phone. */
const come = async (kept) => { const transport = await add(kept); return { transport, answer: send(await (await fetch(kept.sent)).text()) }; };
newer_app.signIns.expect();
const seventh = new Kept(), coming = await come(seventh), straight = await coming.answer;
assert.ok(straight.status === 302 && !newer_app.signIns.asking);
await coming.transport.finishAuth(new URL(straight.headers.get("Location")).searchParams.get("code"));
assert.equal(await status(`/mcp/${id}`, post(list, seventh.kept.access_token)), 200);
const uninvited = await come(new Kept());
await until_asked(newer_app);
newer_app.signIns.decide(false);
assert.equal((await uninvited.answer).status, 200);
// The owner chose Claude. One that only calls itself that has to ask; Claude itself doesn't.
newer_app.signIns.expect("Claude");
const false_name = `r.${b64(JSON.stringify({ n: "Claude", r: ["https://example.com/cb"] }))}`;
const posing = send(await (await fetch(BASE + ask({ client_id: false_name, redirect_uri: "https://example.com/cb" }))).text());
await until_asked(newer_app);
assert.ok(newer_app.signIns.asking.client.name === "Claude" && !newer_app.signIns.asking.client.sure);
newer_app.signIns.decide(false);
assert.equal((await posing).status, 200);
const true_name = `r.${b64(JSON.stringify({ n: "Whatever", r: ["https://claude.ai/api/mcp/auth_callback"] }))}`;
const chosen = await send(await (await fetch(BASE + ask({ client_id: true_name, redirect_uri: "https://claude.ai/api/mcp/auth_callback" }))).text());
assert.ok(chosen.status === 302 && !newer_app.signIns.asking && newer_app.asked.findLast((m) => m.auth === "approve").client.name === "Claude");
step("the AI that the owner has just chosen comes in without a question, once; any other has to ask, also one that takes its name");

// The page was made for one app, and another one is there when it is sent.
newer_app.socket.close();
await wait(300);
const back_again = await phone();
const renewed = await send(plain);
assert.ok(renewed.status === 200 && !back_again.asked.some((m) => m.auth));
const now_numbered = await answer(renewed, back_again);
assert.equal(now_numbered.status, 302);
back_again.socket.close();
await wait(300);
const last = await phone({ number: false });
const from_before = fetch(`${BASE}/authorize`, { method: "POST", body: opened.fields, redirect: "manual" });
await until_asked(last);
last.signIns.decide(true);
assert.equal((await from_before).status, 302);
last.socket.close();
step("a page without a number never reaches an app that wants one, and one with a number is good for both");
process.exit(0);
