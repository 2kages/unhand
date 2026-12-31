// Sign-in for AIs that want one (OAuth 2.1, as MCP asks for it). The relay keeps nothing of it: the owner says yes in the app
// on the phone, and the phone hands out the tokens and remembers who got one. Here are only the pages and the passing on.
//
// One address per phone, `/mcp/<id>`, which is no secret. Who signs in for which phone is in `resource`, which MCP clients must
// send; so there is one authorization server for all phones, at the root, and its metadata is the same for everybody.

import { DEVICES } from "./tools.js";

// 20 in apps from before 31 December 2026, see index.js.
const ID = /^(?:[a-z0-9]{10}|[a-z0-9]{20})$/;
const ABOUT = /^\/\.well-known\/oauth-protected-resource\/mcp\/([a-z0-9]{10}|[a-z0-9]{20})$/;
// Where the code goes says who gets in, whatever name a client gives itself. The iPhone app relies on these names: it lets the AI
// that its owner has just chosen in without a question if `sure` and the name are right. So don't change one, and add only places
// that belong to that maker alone.
const MAKERS = [[/^chatgpt\.com$/, "ChatGPT"], [/^claude\.(ai|com)$/, "Claude"], [/^oauth-redirect(-sandbox|-test)?\.googleusercontent\.com$/, "Gemini"]];
const WAIT_MS = 120_000; // for the owner to open the app and answer
const NEVER = ["javascript:", "data:", "vbscript:", "file:", "blob:", "about:", "ws:", "wss:", "ftp:"];
const OPEN = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*", "Access-Control-Allow-Methods": "GET, POST, OPTIONS" };

const json = (body, status = 200, more) => new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...OPEN, ...more } });
export const sha = async (text) => [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))].map((b) => b.toString(16).padStart(2, "0")).join("");
const url = (text) => { try { return new URL(text); } catch { return null; } };
const local = (at) => at.protocol === "http:" && ["localhost", "127.0.0.1", "[::1]"].includes(at.hostname);
const pack = (value) => btoa(String.fromCharCode(...new TextEncoder().encode(JSON.stringify(value)))).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const unpack = (text) => JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(text.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0))));
const safe = (text) => String(text).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

/** A place a code may be sent to: a web page over HTTPS, a program on the same computer, or an app's own scheme. */
function sound(redirect) {
  const at = typeof redirect === "string" && redirect.length <= 500 && url(redirect);
  return !!at && !at.hash && !NEVER.includes(at.protocol) && (at.protocol !== "http:" || local(at));
}

/** A program on the same computer listens on whatever port is free (RFC 8252). */
function same(registered, given) {
  if (registered === given) return true;
  const [a, b] = [url(registered), url(given)];
  return !!a && !!b && local(a) && local(b) && a.hostname === b.hostname && a.pathname === b.pathname && a.search === b.search;
}

/** Who a client says it is and where it takes codes; null: not known. Nothing is kept: either the id holds it all (it was made by
 *  `/register`, RFC 7591 A.5.2, and anybody may register, so it is not signed either), or the id is the address of a document
 *  its maker publishes (a Client ID Metadata Document). */
async function client(id) {
  try {
    if (id.startsWith("r.")) {
      const { n, r } = unpack(id.slice(2));
      return Array.isArray(r) && r.length && r.every(sound) ? { name: String(n), redirects: r } : null;
    }
    const at = url(id);
    if (!at || at.protocol !== "https:" || at.pathname === "/" || at.hash || at.username || !at.hostname.includes(".") || /^[\d.]+$|:/.test(at.hostname)) return null;
    const answer = await fetch(at, { redirect: "manual", headers: { Accept: "application/json" }, signal: AbortSignal.timeout(5000) });
    if (answer.status !== 200) return null;
    // No more of it is read than such a document needs.
    let text = "";
    for await (const part of answer.body.pipeThrough(new TextDecoderStream())) if ((text += part).length > 20_000) return null;
    const doc = JSON.parse(text);
    if (doc?.client_id !== id || !Array.isArray(doc.redirect_uris) || !doc.redirect_uris.every(sound)) return null;
    return { name: String(doc.client_name ?? at.hostname), redirects: doc.redirect_uris };
  } catch {
    return null;
  }
}

function metadata(origin) {
  return {
    issuer: origin, authorization_endpoint: `${origin}/authorize`, token_endpoint: `${origin}/token`, registration_endpoint: `${origin}/register`,
    response_types_supported: ["code"], grant_types_supported: ["authorization_code"], code_challenge_methods_supported: ["S256"],
    token_endpoint_auth_methods_supported: ["none"], client_id_metadata_document_supported: true, authorization_response_iss_parameter_supported: true,
  };
}

async function register(request) {
  const { redirect_uris, client_name } = await request.json().catch(() => ({}));
  if (!Array.isArray(redirect_uris) || !redirect_uris.length || redirect_uris.length > 10 || !redirect_uris.every(sound)) {
    return json({ error: "invalid_redirect_uri", error_description: "redirect_uris: https, http on localhost, or an app's own scheme" }, 400);
  }
  const name = String(client_name ?? "").slice(0, 60);
  return json({ client_id: `r.${pack({ n: name, r: redirect_uris })}`, client_name: name, redirect_uris, token_endpoint_auth_method: "none",
    grant_types: ["authorization_code"], response_types: ["code"], client_id_issued_at: Math.floor(Date.now() / 1000) }, 201);
}

/** What a request to sign in asks for, checked; or `{ wrong }`. The page sends it all back, so it is checked again then. */
async function wish(of, origin, phone) {
  const [id, redirect, challenge, resource] = ["client_id", "redirect_uri", "code_challenge", "resource"].map((name) => String(of.get(name) ?? ""));
  const who = id.length <= 2000 && (await client(id));
  if (!who) return { wrong: "This AI app is not known here. Add the address to it once more." };
  if (!who.redirects.some((registered) => same(registered, redirect))) return { wrong: "This AI app asked to be answered at a place that is not its own." };
  const device = resource.startsWith(`${origin}/mcp/`) ? resource.slice(origin.length + 5) : "";
  const state = ID.test(device) && (await phone(device).signIn());
  if (!state) return { wrong: "The AI app did not say which phone it wants, or the Unhand app on that phone is too old to let an AI sign in." };
  if (of.get("response_type") !== "code" || of.get("code_challenge_method") !== "S256" || !/^[\w.~-]{43,128}$/.test(challenge)) return { wrong: "This AI app signs in in a way that is not safe enough." };
  const at = url(redirect);
  const host = at.protocol === "https:" ? at.hostname : local(at) ? "localhost" : at.protocol;
  const maker = at.protocol === "https:" && MAKERS.find(([test]) => test.test(host))?.[1];
  // `sure`: the name is the one of the maker that the code goes to. Otherwise it is only what the client calls itself.
  return { id, redirect, challenge, device, platform: state.platform, here: state.here, number: state.number, state: of.get("state"), client: { id, name: (maker || who.name || host).slice(0, 60), host, sure: !!maker } };
}

/** `wrong`: it did not work, and why. Without it the page waits for the phone, with a `number` if the app there wants one. */
function page({ wish, wrong, fields, number }) {
  const nonce = crypto.randomUUID();
  const hidden = (all) => [...all].map(([name, value]) => `<input type="hidden" name="${safe(name)}" value="${safe(value)}">`).join("");
  const device = wish && DEVICES[wish.platform].name;
  const head = wish && `<h1>${safe(wish.client.name)} wants to use your ${device}</h1>
<p class="where">${wish.client.host === "localhost" ? "A program on this computer gets the access. It calls itself that name; nobody has checked it."
    : wish.client.sure ? `The access goes to <b>${safe(wish.client.host)}</b>.`
    : `The access goes to <b>${safe(wish.client.host)}</b>. It calls itself that name; nobody has checked it.`}</p>`;
  // The page is sent off at once and stays on the screen until the phone has answered.
  const form = wish && `<form method="post" action="/authorize">${hidden(fields)}<noscript><button>Continue</button></noscript></form>`;
  const send = `<script nonce="${nonce}">document.forms[0].submit()</script>`;
  const body = !wish ? `<h1>This did not work</h1><p class="wrong">${safe(wrong)}</p>`
    : wrong ? `${head}
<p class="wrong">${safe(wrong)}</p>
<form method="get" action="/authorize">${hidden(fields)}<button>Try again</button></form>`
    : !number ? `${head}
<p class="waits">Connecting to your ${device}…</p>
<p class="small">Open the <b>Unhand</b> app on it and tap <b>Allow</b>, if it asks.</p>
${form}
${send}`
    : `${head}
<p>Open the <b>Unhand</b> app on your ${device} and tap this number there:</p>
<p class="number">${number}</p>
<p class="small waits">Waiting for your ${device}…</p>
${form}
<p class="small">${wish.here ? "Not you who added this? Close this page. Without your tap on the phone nothing happens." : "No numbers in the app? Then tap <b>Allow</b> there, if it asks."}</p>
${send}`;
  const html = `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>Unhand</title>
<style>body{font:17px/1.45 system-ui,sans-serif;margin:0 auto;padding:32px 20px;max-width:440px;color:#111;background:#fff}h1{font-size:24px;line-height:1.2}
.number{font:600 64px ui-monospace,monospace;letter-spacing:.1em;text-align:center;margin:8px 0;padding:12px;border:2px solid #111;border-radius:16px}
button{font:600 17px system-ui;width:100%;padding:14px;border:0;border-radius:12px;background:#111;color:#fff;margin-top:8px}.where{background:#f2f2f2;padding:12px;border-radius:12px}
.wrong{color:#b00020}.small{color:#666;font-size:14px;margin-top:24px}.waits{text-align:center;margin-top:8px;animation:waits 1.6s ease-in-out infinite}@keyframes waits{50%{opacity:.35}}
@media(prefers-color-scheme:dark){body{background:#111;color:#eee}.number{border-color:#eee}button{background:#eee;color:#111}.where{background:#222}.small{color:#999}.wrong{color:#ff8a80}}</style>
${body}</html>`;
  return new Response(html, { status: wish ? 200 : 400, headers: { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "X-Frame-Options": "DENY", "Content-Security-Policy": `default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-${nonce}'; frame-ancestors 'none'`, "Referrer-Policy": "no-referrer" } });
}

/** The page that sends the owner to the phone, and the wait for its answer. An app that calls in with `X-Sign-In-Number: 0` lets
 *  the AI in that its owner has just gone to add, and asks them about every other one. Older apps show the number of the page among
 *  others: who taps the right one has this page before them, and not a request that somebody else started. */
async function authorize(request, { origin, searchParams }, phone) {
  const sent = request.method === "POST";
  const fields = sent ? await request.formData() : searchParams;
  const number = sent && fields.get("number");
  fields.delete("number");
  const asked = await wish(fields, origin, phone);
  if (asked.wrong) return page(asked);
  // Also if another app has called in since the page was made, one that wants a number.
  if (!sent || (number == null && asked.number)) {
    if (!asked.number) return page({ wish: asked, fields });
    const made = String(10 + (crypto.getRandomValues(new Uint8Array(1))[0] % 90));
    fields.set("number", made);
    return page({ wish: asked, fields, number: made });
  }
  if (number != null && !/^[1-9]\d$/.test(number)) return page({ wrong: "This page was not sent as it was made." });
  const reply = await phone(asked.device).ask({ auth: "approve", ...(number != null && { number }), client: asked.client, redirect: asked.redirect, challenge: asked.challenge }, WAIT_MS, true);
  if (!reply) return page({ wish: asked, fields, wrong: `Your ${DEVICES[asked.platform].name} did not answer. Open the Unhand app on it, then try again.` });
  if (!reply.code) return page({ wish: asked, fields, wrong: `It was not allowed on your ${DEVICES[asked.platform].name}.` });
  const back = new URL(asked.redirect);
  // The phone's id goes in front, so that `/token` knows whom to ask.
  back.searchParams.set("code", `${asked.device}.${reply.code}`);
  if (asked.state != null) back.searchParams.set("state", asked.state);
  back.searchParams.set("iss", origin);
  return new Response(null, { status: 302, headers: { Location: back.href, "Cache-Control": "no-store" } });
}

/** The AI trades its code for a token. Only the phone can tell whether the code is good, so without the phone: later. */
async function token(request, phone) {
  const form = await request.formData().catch(() => null);
  if (form?.get("grant_type") !== "authorization_code") return json({ error: "unsupported_grant_type" }, 400);
  const [device, code] = String(form.get("code") ?? "").split(".");
  const state = ID.test(device) && code && (await phone(device).signIn());
  if (!state) return json({ error: "invalid_grant" }, 400);
  const reply = await phone(device).ask({ auth: "token", code, verifier: String(form.get("code_verifier") ?? ""), client: String(form.get("client_id") ?? ""), redirect: String(form.get("redirect_uri") ?? "") });
  if (!reply) return json({ error: "temporarily_unavailable", error_description: "The phone is not connected." }, 503, { "Retry-After": "5" });
  // It does not run out: the owner takes it away in the app, and the phone looks at it with every call.
  return reply.token ? json({ access_token: reply.token, token_type: "Bearer" }) : json({ error: "invalid_grant" }, 400);
}

/** The answer to anything that belongs to signing in; nothing for other paths. `phone(id)`: that phone's object. */
export async function signIn(request, at, phone) {
  const { pathname, origin } = at;
  const about = ABOUT.exec(pathname);
  const known = ["/.well-known/oauth-authorization-server", "/register", "/token"].includes(pathname) || about;
  if (known && request.method === "OPTIONS") return new Response(null, { status: 204, headers: OPEN });
  if (pathname === "/.well-known/oauth-authorization-server") return json(metadata(origin));
  // Not for a phone whose app is too old to take sign-ins. There, as before: no sign-in, the address is the key.
  if (about) return (await phone(about[1]).signIn()) ? json({ resource: `${origin}/mcp/${about[1]}`, authorization_servers: [origin], bearer_methods_supported: ["header"], resource_name: "Unhand" }) : undefined;
  if (pathname === "/register" && request.method === "POST") return register(request);
  if (pathname === "/authorize" && ["GET", "POST"].includes(request.method)) return authorize(request, at, phone);
  if (pathname === "/token" && request.method === "POST") return token(request, phone);
}

/** Whether a call to `/mcp/<id>` may go on: `{ platform, grant }`, or the answer that sends the AI to sign in. Null: no such
 *  phone. `grant` is the SHA-256 of the token; the phone looks at it again with every command, and knows who it is. */
export async function admit(request, { origin, pathname }, phone) {
  const state = await phone.signIn();
  if (!state) return null;
  const token = /^Bearer ([a-z0-9]{32,64})$/.exec(request.headers.get("Authorization") ?? "")?.[1];
  const grant = token && (await sha(token));
  // Without the phone nobody can tell, and nothing can be done to it either: then the AI keeps its connection and hears that
  // the phone is away. Only the phone's own "no" sends the AI back to sign in.
  if (grant && (!state.here || (await phone.ask({ auth: "check", grant }))?.ok !== false)) return { platform: state.platform, grant };
  const challenge = `Bearer resource_metadata="${origin}/.well-known/oauth-protected-resource${pathname}"${token ? ', error="invalid_token"' : ""}`;
  return new Response(null, { status: 401, headers: { "WWW-Authenticate": challenge, ...OPEN, "Access-Control-Expose-Headers": "WWW-Authenticate" } });
}
