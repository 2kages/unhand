// The parts every screen is made of, and the app after setup: Control, History, AI, Talk to AI, Settings. iPhone.
// Each screen is a template over ../copy.js (made from copy.json). `lang` 0 English, 1 Vietnamese. Setup and the moment an AI connects: setup.js. The list of states: states.js.
let lang = 0;

const HOST = "mcp.unhand.dev";
const SIGNIN = `https://${HOST}/mcp/k7m2x9q4hd`; // where an AI signs in: the id only, no key, so it is no secret
const KEYED = `${HOST}/mcp/…2m9q`; // the address with the key, the way the app shows it
const PAGE = () => (lang ? "Chế độ nhà phát triển" : "Developer Mode"); // iOS's own name for that page
const SHOTS = "../shots/"; // real screenshots
const esc = (s) => String(s).replace(/[&<]/g, (c) => ({ "&": "&amp;", "<": "&lt;" })[c]);
const t = (key, values = {}) => esc(COPY[key]?.[lang] ?? `?${key}?`).replaceAll(" › ", "\u00a0› ").replace(/{(\w+)}/g, (_, k) => values[k] ?? { ai: "ChatGPT", keep: COPY["pics.24h"][lang], page: PAGE(), version: "26.4", host: HOST }[k] ?? `{${k}}`);
const say = (en, vi) => esc(lang ? vi : en); // sample data and other apps' words, not our copy
// Besides Material Symbols (icons.js): a few plain ones of our own, 24 x 24.
const OWN = {
  more: `<circle cx="5" cy="12" r="2"/><circle cx="12" cy="12" r="2"/><circle cx="19" cy="12" r="2"/>`,
  updown: `<path d="M8 10l4-4 4 4M8 14l4 4 4-4" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>`,
  restart: `<path d="M19 12a7 7 0 1 1-2.2-5.1M19 3.5V7.5h-4" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>`,
  lock_open: `<path d="M7 11V8a5 5 0 0 1 9.6-2M7 11h10a1.5 1.5 0 0 1 1.5 1.5v6A1.5 1.5 0 0 1 17 20H7a1.5 1.5 0 0 1-1.5-1.5v-6A1.5 1.5 0 0 1 7 11z" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>`,
  image: `<path d="M5 5h14a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1zm0 11 4-4 3 3 3-4 5 5" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/>`,
};
const icon = (name, size = 20) => (OWN[name] ? `<svg width="${size}" height="${size}" viewBox="0 0 24 24">${OWN[name]}</svg>` : `<svg width="${size}" height="${size}" viewBox="0 -960 960 960"><path d="${ICONS[name]}"/></svg>`);

// ---------- parts: the same few on every screen ----------
const GLYPH = { passed: () => icon("check", 16), fail: () => icon("close", 15), wait: () => "!" };
const node = (kind, inside) => `<span class="node"><i class="${kind}">${inside ?? GLYPH[kind]?.() ?? ""}</i></span>`;
const part = (above, mark, below, body) => `<div class="part"><div class="rail"><i class="seg top ${above}"></i>${mark}<i class="seg bottom ${below}"></i></div><div>${body}</div></div>`;
const btn = (text, { kind = "", go, small, glyph } = {}) => `<button class="btn ${kind} ${small ? "small" : ""}" ${go ? `data-go="${go}"` : ""}>${glyph ? icon(glyph, 18) : ""}${text}</button>`;
const main = (text, go, glyph) => btn(text, { kind: "primary", go, glyph });
const quiet = (text, go) => btn(text, { kind: "plain", go });
const row = (glyph, title, { sub, value, go, more = "chevron_right", cls = "" } = {}) => `<button class="row ${cls} ${glyph ? "" : "bare"}" ${go ? `data-go="${go}"` : ""}>${glyph ? icon(glyph) : ""}<div>${title}${sub ? `<p>${sub}</p>` : ""}</div>${value ? `<span class="value">${value}</span>` : ""}${more ? `<span class="more">${icon(more, 20)}</span>` : ""}</button>`;
const card = (inside, cls = "") => `<div class="card ${cls}">${inside}</div>`;
const section = (key) => `<div class="section">${t(key)}</div>`;
const closed = (title, body, open) => `<details class="more" ${open ? "open" : ""}><summary>${title}${icon("chevron_right", 18)}</summary>${body}</details>`;
const waiting = (text) => `<div class="waiting">${node("busy")}<p>${text}</p></div>`;
const lines = (...keys) => `<div class="ob-art lines"><ol>${keys.map((key, i) => `<li><i>${i + 1}</i><span>${t(key)}</span></li>`).join("")}</ol></div>`;
const toggle = (isOn, go) => `<span class="switch ${isOn ? "on" : ""}" data-go="${go}"></span>`;

const statusBar = () => `<div class="status"><span>9:41</span><span>${icon("signal_cellular_alt", 17)}${icon("wifi", 17)}<i class="batt"></i></span></div>`;
const backBtn = (go) => `<button class="round" data-go="${go}">${icon("chevron_left", 26)}</button>`;
const bar = (title, { to, right = `<span class="gap"></span>` } = {}) => `<div class="bar">${backBtn(to)}<div class="mid">${title}</div>${right}</div>`;
/** `system`: iOS asks, in its own look, not ours. */
const alertBox = (title, text, choices, { system } = {}) => `<div class="over"><div class="alert ${system ? "system" : ""}"><h2>${title}</h2><p>${text}</p><div class="choices">${choices.map(([label, cls = "", go]) => `<button class="${cls}" ${go ? `data-go="${go}"` : ""}>${label}</button>`).join("")}</div></div></div>`;
/** A sheet: what belongs to the screen below it and keeps it in view. `shut`: where a tap beside it leads. */
const sheet = (inside, shut) => `<div class="over bottom" ${shut ? `data-go="${shut}"` : ""}><div class="sheet" data-stay>${inside}</div></div>`;

// ---------- the tabs ----------
const TABS = [["control", "toggle_on"], ["history", "history"], ["ai", "forum"], ["settings", "settings"]];
/** `badge`: the tab where the owner has something to do, in amber. */
const tabs = (on, badge) => `<nav class="tabs">${TABS.map(([k, glyph]) => `<button class="${k === on ? "on" : ""}" data-tab="${k}">${icon(glyph, 24)}<span>${t(`tab.${k}`)}</span>${badge === k ? `<i class="badge"></i>` : ""}</button>`).join("")}</nav>`;
/** A first page of a tab: a large title, no bar. `trail`: one quiet button beside the title. */
const root = (tab, title, body, { trail = "", over = "", badge } = {}) =>
  `${statusBar()}<div class="scroll"><div class="large"><h1>${title}</h1>${trail}</div>${body}</div>${tabs(tab, badge)}<div class="foot"></div>${over}`;
/** A page inside a tab: back, a small title, the tabs stay. */
const inner = (tab, barHtml, body, { over = "" } = {}) => `${statusBar()}${barHtml}<div class="scroll">${body}</div>${tabs(tab)}<div class="foot"></div>${over}`;
/** A flow with one main button at the bottom: no tabs, like setup. */
const flow = (barHtml, body, dock, { over = "" } = {}) => `${statusBar()}${barHtml}<div class="scroll ob">${body}</div>${dock ? `<div class="dock">${dock}</div>` : ""}<div class="foot"></div>${over}`;

// ---------- 1 · Control: one switch, its state, and the check in the same card ----------
const LEGS = ["test.leg.vpn", "test.leg.relay.ios", "test.leg.phone", "test.leg.press"];
/** The legs of the check, only when one is broken: [kind, why] for each. */
const legs = (list) => `<div class="legs">${list.map(([kind, why], i) => part(i ? (list[i - 1][0] === "passed" ? "live" : "cut") : "none", node(kind), i < list.length - 1 ? (kind === "passed" ? "live" : "cut") : "none", `<div class="leg">${t(LEGS[i])}</div>${why ? `<p class="say">${t(why)}</p>` : ""}`)).join("")}</div>`;
/**
 * The Control tab. The heading answers one question, can an AI use this iPhone now, and the card says why: the two never say the same. One card: the switch, one state line that changes in place, at most one sentence, at most one button.
 * `check`: "idle" the button, "run" the real button the check presses (same place, same size, so the card doesn't move), "hit" pressed.
 * `top`: the one thing that comes before the switch (setup not finished). `last`: the last request, as History shows it, only when all is well.
 */
function control({ on = true, kind = "live", state = "control.ready", body, stamp, fix, check, broken, top = "", last, badge, over, h1 } = {}) {
  h1 ??= check || (on && kind === "live" && state === "control.ready") ? "home.live.ios" // while a check runs nothing has changed yet
    : on && ["busy", "live"].includes(kind) ? "home.notYet" : "home.cannot"; // on its way, or off or broken
  const zone = check === "idle" ? btn(t("home.test"), { go: "ctl-checking", kind: "zone" })
    : check ? `<button class="btn zone aim ${check === "hit" ? "hit" : ""}"><i></i>${t(check === "hit" ? "test.pressed" : "test.target")}</button>` : "";
  const hero = `<div class="hero-head">${t("home.control")}${toggle(on, on ? "ctl-off" : "ctl-ready")}</div>
    <div class="hero-state">${node(kind)}<p class="state ${kind === "passed" ? "live" : kind}">${t(state)}</p>${stamp ? `<span class="stamp">${t(stamp)}</span>` : ""}</div>
    ${body ? `<p class="say ${body === "control.keep" || check ? "two" : on && !fix ? "do" : ""}">${t(body)}</p>` : ""}${broken ? legs(broken) : ""}
    ${fix ? btn(t(fix[0]), { go: fix[1], kind: fix[2] ?? "primary" }) : ""}${zone}`;
  return root("control", t(h1), `${top}${card(hero, "hero")}
    ${last ? `${section("home.last.title")}${card(talkRow(TALKS()[0], 0))}` : ""}`, { badge, over });
}
const finishCard = () => card(`<p>${t("ai.none")}</p>${btn(t("home.finish.go"), { kind: "primary", go: "ob-add" })}`, "todo");

// ---------- 2 · History: conversations, their steps, and the screenshots in them ----------
const TALKS = () => [
  [say("Find a café that’s open now", "Tìm quán cà phê đang mở cửa"), "ChatGPT", say("5 minutes ago", "5 phút trước"), 7, 1],
  [say("Read the latest notifications", "Đọc các thông báo mới nhất"), "Claude Code", say("yesterday", "hôm qua"), 6, 0],
  [say("Turn on dark mode", "Bật giao diện tối"), "ChatGPT", say("yesterday", "hôm qua"), 4, 0],
  [say("Look up train times to the airport for tomorrow morning", "Xem giờ tàu ra sân bay sáng mai"), "Codex", say("2 days ago", "2 ngày trước"), 19, 0],
  [say("Check the weather for Saturday", "Xem thời tiết thứ Bảy"), "ChatGPT", say("3 days ago", "3 ngày trước"), 5, 0],
  [say("Add milk to the shopping list", "Thêm sữa vào danh sách mua đồ"), "Claude Code", say("last week", "tuần trước"), 8, 0],
];
const talkRow = ([title, client, when, n, failed], i) => `<button class="row bare" data-go="${i ? "conv-gone" : "conv"}"><div><b class="two">${title}</b><p>${client} · ${when} · ${t("history.steps", { n })}${failed ? ` · ${t("history.failed", { n: failed })}` : ""}</p></div><span class="more">${icon("chevron_right", 20)}</span></button>`;
/** Where the screenshots are, the rule about them stands, with the way to change it. */
const rule = (keep = "pics.24h") => `${t("pics.rule", { keep: t(keep) })} <u data-go="his-keep">${t("pics.change")}</u>`;
const keepSheet = (now, back) => sheet(`<h2>${t("pics.title")}</h2><p class="lead">${t("pics.body")}</p>
  ${card(["24h", "7d", "30d"].map((k) => `<button class="row bare" data-go="${k === "7d" ? `${back}-7d` : back}"><div>${t(`pics.${k}`)}</div>${k === now ? `<span class="tick">${icon("check", 22)}</span>` : ""}</button>`).join(""))}`, back);
function history({ empty, swiped, menu, ask, keep, kept = "24h", from = "his" } = {}) {
  const list = TALKS();
  const body = empty ? `<div class="blank"><b>${t("history.empty")}</b><p>${t("home.recent.empty")}</p></div>`
    : `${card(list.map((c, i) => (swiped && i === 1 ? `<div class="undersheet"><button class="trash" data-go="his">${icon("delete", 21)}</button><div class="swiped">${talkRow(c, i)}</div></div>` : talkRow(c, i))).join(""))}
      <p class="after">${t("history.onPhone.ios")} ${rule(`pics.${kept}`)}</p>`;
  const over = ask ? alertBox(t("history.deleteAll.ask"), t("history.deleteAll.body", { n: list.length }), [[t("common.cancel"), "", "his"], [t("history.deleteAll"), "bad", "his-empty"]])
    : menu ? `<div class="over clear" data-go="his"><div class="menu" data-stay><button data-go="his-keep">${t("pics.title")}<span>${t("pics.24h")}</span></button><button class="bad" data-go="his-delete">${t("history.deleteAll")}${icon("delete", 20)}</button></div></div>`
    : keep ? keepSheet(kept, from) : "";
  return root("history", t("history.title"), body, { trail: empty ? "" : `<button class="round" data-go="his-menu">${icon("more", 22)}</button>`, over });
}
/** What the AI saw: sample data, a neutral map app. In the app this is the real screenshot. */
const snap = (found) => `<div class="snap"><i class="road" style="top:300px"></i><i class="road" style="top:470px;rotate:32deg"></i><i class="road" style="top:150px;rotate:74deg;left:120px"></i><i class="pin" style="top:250px;left:130px"></i><i class="pin" style="top:400px;left:250px"></i>
  <div class="find">${found ? say("café", "cà phê") : say("Search Maps", "Tìm trên Bản đồ")}</div>${found ? `<div class="list"><span>Corner Café<small>${say("Open until 22:00 · 200 m", "Mở tới 22:00 · 200 m")}</small></span><span>Green Bean<small>${say("Open until 21:00 · 450 m", "Mở tới 21:00 · 450 m")}</small></span><span>Bánh Mì 25<small>${say("Open until 20:30 · 600 m", "Mở tới 20:30 · 600 m")}</small></span></div>` : ""}</div>`;
const CALLS = () => [
  ["9:36:02", "did.open", { app: say("Maps", "Bản đồ") }, say("Look for cafés on a map", "Để tìm quán trên bản đồ")],
  ["9:36:05", "did.screenshot", {}, say("See what is on the screen", "Xem màn hình đang có gì"), "", 0],
  ["9:36:08", "did.tapOn.ios", { name: say("Search Maps", "Tìm trên Bản đồ") }, say("Start a search", "Bắt đầu tìm")],
  ["9:36:14", "did.type", { text: say("café", "cà phê") }, say("Look for cafés nearby", "Tìm quán gần đây")],
  ["9:36:24", "did.tapOn.ios", { name: say("Open now", "Đang mở cửa") }, say("Only those that are open", "Chỉ lấy quán đang mở"), say("Couldn’t find “Open now”, nothing was tapped.", "Không thấy “Đang mở cửa”, chưa bấm gì.")],
  ["9:36:29", "did.scroll", {}, say("Bring the filters into view", "Kéo tới phần bộ lọc")],
  ["9:36:41", "did.screenshot", {}, say("See the results", "Xem kết quả"), "", 1],
];
/** One conversation. A step that took a screenshot shows it, right in the list. `gone`: older than the limit. */
function conversation({ gone, over = "" } = {}) {
  const [title, client] = TALKS()[0], calls = CALLS(), back = gone ? "conv-gone" : "conv";
  const steps = calls.map(([time, key, values, why, error, picture], i) => {
    const has = picture !== undefined;
    const see = !has ? "" : gone ? `<p class="lost">${icon("image", 16)}${t("pic.gone")}</p>` : `<button class="thumb" data-go="step${picture ? "" : "-first"}">${snap(picture)}</button>`;
    return `<div ${error ? `data-go="step-failed"` : has && !gone ? "" : ""}>${part(i ? "" : "none", node(`dot${error ? " bad" : ""}`), i < calls.length - 1 ? "" : "none", `<div class="kv"><span>${t(key, values)}</span><span class="stamp">${time}</span></div><p class="say">${why}</p>${error ? `<p class="say bad">${error}</p>` : ""}${see}`)}</div>`;
  }).join("");
  return inner("history", bar("", { to: "his", right: `<button class="round">${icon("share", 21)}</button>` }), `
    <div class="head2"><h1>${title}</h1><p class="lead">${client} · ${say(gone ? "29 Dec 2026, 14:02" : "30 Dec 2026, 9:36", gone ? "29 thg 12, 2026, 14:02" : "30 thg 12, 2026, 9:36")} · ${t("history.steps", { n: calls.length })}</p></div>
    ${gone ? "" : `<p class="after">${rule()}</p>`}
    ${card(`<div class="steps-list">${steps}</div>`)}`, { over: over && over(back) });
}
/** One step, on a sheet over its conversation: the screenshot large, then the few facts. What the AI sent and got back is closed. */
function stepSheet(mode) {
  const bad = mode === "failed", found = mode !== "first";
  const [why, when] = bad ? [say("Only those that are open", "Chỉ lấy quán đang mở"), "9:36:24"] : found ? [say("See the results", "Xem kết quả"), "9:36:41"] : [say("See what is on the screen", "Xem màn hình đang có gì"), "9:36:05"];
  const [tool, sent, answer] = bad
    ? ["phone_touch", `action: tap\ntext: ${say("Open now", "Đang mở cửa")}`, say("Couldn’t find “Open now”, nothing was tapped.", "Không thấy “Đang mở cửa”, chưa bấm gì.")]
    : ["phone_screenshot", "–", say("App: Maps · screen 402x874\n[0] \"café\" text field @201,37\n[1] \"Corner Café\" button @201,257", "App: Bản đồ · screen 402x874\n[0] \"cà phê\" text field @201,37\n[1] \"Corner Café\" button @201,257")];
  return (back) => sheet(`<div class="head2"><h2>${bad ? t("did.tapOn.ios", { name: say("Open now", "Đang mở cửa") }) : t("did.screenshot")}</h2><p class="lead small">${why} · ${when} · ${t("call.seconds", { n: say("0.8", "0,8") })}</p></div>
    ${bad ? `<div class="note fail">${icon("error", 18)}<div>${answer}</div></div>` : `<div class="thumb big">${snap(found)}</div>`}
    ${bad ? "" : btn(t("call.picture.share"), { glyph: "share" })}
    ${closed(t("step.details"), `<p class="label">${t("call.sent", { tool: `<span class="mono">${tool}</span>` })}</p><div class="code">${sent}</div><p class="label ${bad ? "bad" : ""}">${t(bad ? "call.returnedError" : "call.returned")}</p><div class="code">${answer}</div>`)}`, back);
}

// ---------- 3 · AI: which AI can get in, adding one, talking to it, and the connection ----------
/** What to do in another app: every step as a line, all in view, because the button leads away from here; above them one real screenshot, that of the step in bold.
    The pictures go on by themselves every four seconds until the owner touches them (not with Reduce Motion); a tap on a line or a swipe brings the picture of that step.
    A step without a file has no picture: it stands in the list only.
    [kind, file, the step, frame around what to tap as left, top, right, bottom in % of the whole picture per language, top of the cut in %].
    The picture is always as wide as the page and never shrinks. Where there is less room it is cut shorter, around what to tap
    (`--ar`: its width by its height, `--mid`: the middle of the frame, as a part of its height). */
const SHOT = { ios: 2556 / 1178, web: 844 / 390 }, SPAN = 34;
const shots = (...list) => `<div class="ob-art shots" style="--ar:${100 / (SHOT[list[0][0]] * SPAN)};--steps:${list.length}"><div class="reel">${list.filter(([, file]) => file).map(([kind, file, , mark, from = 0]) => {
  const [x, y, x2, y2] = mark[lang ? "vi" : "en"] ?? mark.en, ratio = SHOT[kind];
  return `<figure><div class="cut"><div class="pic" style="--mid:${((y + y2) / 2 - from) / SPAN}"><img src="${SHOTS}${kind}/${kind === "web" ? "" : lang ? "vi/" : "en/"}${file}.webp" style="margin-top:${-from * ratio}%" alt=""><i class="mark" style="left:${x}%;top:${((y - from) / SPAN) * 100}%;width:${x2 - x}%;height:${((y2 - y) / SPAN) * 100}%"></i></div></div></figure>`;
}).join("")}</div><ol class="todo-list">${list.map(([, file, step], i) => `<li class="${i ? "" : "on"}" ${file ? `data-step="${i}"` : ""}><i>${i + 1}</i><span>${t(step)}</span></li>`).join("")}</ol></div>`;
/** What came of it, large: it worked, it did not, or something is needed first. */
const bigMark = (kind = "passed", glyph = { passed: "check", fail: "close" }[kind]) => `<div class="ob-art fill mark-stage"><span class="bigmark ${kind}">${icon(glyph, 52)}</span></div>`;
const pairRow = (key, value) => `<div class="row bare"><div class="kv"><span>${t(key)}</span><span>${value}</span></div></div>`;

// Who can get in. Signed in: the phone holds its token and can take it away. With the key: it holds the address, like everyone who has it.
const USERS = () => [
  ["chatgpt", "ChatGPT", say("5 minutes ago", "5 phút trước"), "chatgpt.com", say("30 Dec 2026", "30 thg 12, 2026")],
  ["claudecode", "Claude Code", say("yesterday", "hôm qua")],
];
/** One AI, on a sheet: where its access goes, and the one way to take it away. */
function userSheet(who) {
  const [, name, used, host, since] = USERS().find(([k]) => k === who);
  return sheet(`<h2>${name}</h2>
    ${card(host ? pairRow("ai.goes", host) + pairRow("ai.since", since) + pairRow("ai.lastUsed", used) : pairRow("ai.how", t("ai.keyAddress")) + pairRow("ai.lastUsed", used))}
    ${host ? "" : `<p class="lead small">${t("ai.key.cut")}</p>`}
    ${btn(t("ai.history"), { glyph: "history", go: "his" })}
    <button class="btn plain bad" data-go="${host ? "ai-leave" : "ai-change"}">${t(host ? "signin.remove" : "settings.changeAddress")}</button>`, "ai");
}
/** The address with the key: the same sheet and the same words wherever it opens. `rest`: what only the AI tab offers. */
const keySheet = (go, shut, copied, rest = "") => sheet(`<h2>${t("ai.keyAddress")}</h2><div class="address">${KEYED}</div>${trouble("wait", "error", `${t("home.address.warn")} ${t("key.noAsk")}`)}<p class="lead small">${t("key.how")}</p>
  ${main(copied ? t("common.copied") : t("home.address.copy"), go, copied ? "check" : "content_copy")}${rest}`, shut);
function ai({ none, off, relay, address, copied, ask, badge, who, leave, gone } = {}) {
  const over = ask ? alertBox(t("settings.changeAddress.ask"), t("settings.changeAddress.body"), [[t("common.cancel"), "", "ai-address"], [t("settings.changeAddress"), "bad", "ai"]])
    : leave ? alertBox(t("signin.remove.ask", { ai: "ChatGPT" }), t("signin.remove.body"), [[t("common.cancel"), "", "ai-chatgpt"], [t("signin.remove.go"), "bad", "ai-removed"]])
    : who ? userSheet(who)
    : address ? keySheet("ai-address-copied", "ai", copied, `${btn(t("home.address.share"), { glyph: "share" })}<button class="btn plain bad" data-go="ai-change">${t("settings.changeAddress")}</button>`) : "";
  const line = off ? ["", "", "mcp.off.body.ios"] : relay ? ["busy", "mcp.connecting.ios", "mcp.connecting.body"] : []; // off: the switch says it
  return root("ai", t("home.node.ai"), `
    ${none ? `<div class="blank left"><p>${t("ai.none")}</p>${main(t("home.finish.go"), "add")}</div>`
      : `${section("ai.can")}${card(USERS().filter(([k]) => !(gone && k === "chatgpt")).map(([k, name, used]) => row("", `<b>${name}</b>`, { value: used, go: `ai-${k}` })).join("") + row("", t("ai.addMore"), { go: "add", more: "add_circle" }))}
        ${card(row("graphic_eq", `<b>${t("home.talk")}</b>`, { sub: t("home.talk.body"), go: "talk" }))}`}
    ${section("settings.connection")}
    ${card(`<div class="row"><div><b>${t("mcp.allow")}</b>${line[1] ? `<p class="state ${line[0]}">${t(line[1])}</p>` : ""}${line[2] ? `<p>${t(line[2])}</p>` : ""}</div>${toggle(!off, off ? "ai" : "ai-off")}</div>${relay ? `<div class="row-fix">${btn(t("mcp.again"), { small: true, go: "ai" })}</div>` : ""}`
      + row("", t("ai.keyAddress"), { sub: t("ai.key.too"), go: "ai-address" }))}`, { over, badge });
}
// Which AIs are named: only those with a run we can point to (docs/clients.md). [name, the page or the command, the tag in the menu]
const AIS = {
  chatgpt: ["ChatGPT", "chatgpt.com/plugins", "ai.chatgpt"],
  claudecode: ["Claude Code", `claude mcp add --transport http --scope user phone ${SIGNIN}`, "ai.computer"],
  codex: ["Codex", `codex mcp add phone --url ${SIGNIN}`, "ai.computer"],
  other: ["", "", "ai.other.body"],
};
/** Real screenshots of ChatGPT's page. With sign-in its "Authentication" stays as it is, so the picture of that field is not shown. */
const GPT = [["web", "add-menu", "shot.gpt.add", { en: [40, 16.6, 94, 21] }, 0], ["web", "form", "shot.gpt.url.ios", { en: [8.5, 48.2, 91.5, 52.8] }, 23.6], ["web", "form-bottom", "shot.gpt.create", { en: [51, 90.6, 92, 95.5] }, 66], ["web", "continue", "shot.gpt.go", { en: [13.5, 34, 85.5, 39.5] }, 10.4]];
const stepsBar = (now) => `<div class="steps">${[1, 2, 3, 4, 5].map((n) => `${n > 1 ? `<u class="${n <= now ? "done" : ""}"></u>` : ""}<i class="${n < now ? "done" : n === now ? "now" : ""}"></i>`).join("")}</div>`;
/**
 * Add to your AI: one page. The AI is chosen in the bar (the last one used is already there), the button does what the app can do,
 * and the page goes on by itself: the AI asks to get in, the owner answers on this phone (setup.js, `asking`), and it is connected.
 * `setup`: the same page as step 4 of the setup. `key`: the way without a question, for an AI that cannot sign in.
 */
function add(which = "chatgpt", { mode, menu, help, setup, key } = {}) {
  const [name, command, tag] = AIS[which], chat = which === "chatgpt", other = which === "other", values = { ai: name };
  const here = setup ? "ob-add" : "add", id = (k) => (k === "chatgpt" ? here : `${here}-${k}`);
  const pick = `<button class="pick" data-go="${menu ? id(which) : `${id(which)}-menu`}">${name || t("ai.other")}${icon("updown", 18)}</button>`;
  const done = mode === "done", wait = mode === "waiting";
  // Once it is in there is nothing left to choose or to put off.
  const top = done ? `<div class="bar"><span class="gap"></span>${setup ? stepsBar(4) : `<div class="mid"></div>`}<span class="gap"></span></div>`
    : `<div class="bar">${backBtn(setup ? "ob-test-passed" : "ai")}${setup ? stepsBar(4) : `<div class="mid">${pick}</div>`}${setup ? `<button class="pill" data-go="ctl-finish">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>${setup ? `<div class="pickrow">${pick}</div>` : ""}`;
  const art = done ? bigMark() : chat ? shots(...GPT) : other ? `<div class="ob-art fill">${lines("guide.other.1", "guide.other.2", "guide.other.3")}</div>` : `<div class="ob-art fill"><div class="cmd boxed">${command.replace(/-/g, "-\u2060").replace(" https", "\nhttps")}</div></div>`; // a flag is not cut in two, the address stands on its own line
  const words = done ? `<div class="intro"><h1 class="display">${t("add.done", values)}</h1><p class="lead">${t("add.done.body")}</p></div>`
    : `<div class="intro"><h1 class="display">${chat ? t("guide.connect", values) : other ? t("guide.other.title") : t("guide.command.title")}</h1><p class="lead">${t(other ? "guide.asks.other" : "guide.asks", values)}</p></div>
      ${wait ? waiting(t(other ? "ob.try.waiting.other" : "ob.try.waiting", values)) : ""}
      ${closed(t(chat ? "guide.help" : "guide.more"), `<p>${t(other ? "guide.other.note.ios" : chat ? "guide.chatgpt.note" : `guide.${which}.note.ios`)}</p><p>${t("guide.noNumber")} <u data-go="${id(which)}-key">${t("guide.useKey")}</u></p>${chat || other ? `<p><u>${t("guide.computer.ios")}</u></p>` : ""}`, help)}`;
  const give = chat ? t("guide.go.ios", values) : other ? t("home.address.copy") : t("guide.command.send");
  const dock = done ? main(t(setup ? "common.continue" : "common.done"), setup ? "ob-try" : "ai")
    : wait ? btn(give, { glyph: chat ? undefined : other ? "content_copy" : "share" })
    : main(give, `${id(which)}-waiting`, chat ? undefined : other ? "content_copy" : "share") + (chat || other ? "" : quiet(t("guide.command.copy")));
  const over = menu ? `<div class="over clear" data-go="${id(which)}"><div class="menu mid-menu ${setup ? "low" : ""}" data-stay>${Object.entries(AIS).map(([k, [n, , note]]) => `<button data-go="${id(k)}"><b>${n || t("ai.other")}</b><span>${k === which ? icon("check", 20) : t(note)}</span></button>`).join("")}</div></div>`
    : key ? keySheet(`${id(which)}-waiting`, `${id(which)}-help`) : "";
  return flow(top, `${art}${words}`, dock, { over });
}


// ---------- Talk to AI: start it, and the ways to start it without the app ----------
const SETUP = ["setup.1", "setup.2", "setup.3", "setup.4"];
/** The steps the app does by itself, as a line. `at`: the step going on; `broke`: it stopped there. */
const setupLine = (at, broke) => `<div class="legs">${SETUP.map((key, i) => { const kind = i < at ? "passed" : i === at ? (broke ? "fail" : "busy") : "next"; return part(i ? (i <= at ? "live" : "") : "none", node(kind, kind === "next" ? i + 1 : undefined), i < SETUP.length - 1 ? (i < at ? "live" : "") : "none", `<div class="leg">${t(key)}</div>`); }).join("")}</div>`;
/** `auto`: the app sets Back Tap up by itself. Not built, so the page as it ships leads to the three steps. */
function talk({ state, vocal, help, manual, auto = !!state && state !== "vocal-wait" } = {}) {
  const set = state === "on";
  const over = state === "run" ? sheet(`<h2>${t("setup.title")}</h2>${setupLine(0)}<div class="note wait">${icon("touch_app", 18)}<div>${t("setup.hands")}</div></div>`)
    : state === "done" ? sheet(`<div class="won">${node("passed")}<h2>${t("setup.done")}</h2></div><p class="lead">${t("setup.done.body")}</p>${main(t("common.done"), "talk-on")}`)
    : state === "stopped" ? sheet(`<h2>${t("setup.stopped")}</h2>${setupLine(2, true)}<p class="lead">${t("setup.stopped.body")}</p>${main(t("common.retry"), "talk-run")}${quiet(t("setup.self"), "talk-manual")}`, "talk")
    : manual ? sheet(`<h2>${t("manual.title")}</h2>${lines("manual.1", "manual.2", "manual.3")}${main(t("voice.shortcut.open"), "talk")}`, "talk") : "";
  return inner("ai", bar("", { to: "ai" }), `
    <div class="head2"><h1>${t("voice.title")}</h1><p class="lead">${t("voice.body")}</p></div>
    ${main(t("home.talk"), undefined, "graphic_eq")}
    ${section("talk.ways")}
    ${card(`<div class="row top">${icon("record_voice_over")}<div><b>${t("voice.siri.say")}</b><p>${t("voice.siri.body")}</p></div><span class="tick">${icon("check", 22)}</span></div>
      <div class="row top">${icon("vibration")}<div><b>${t("voice.back")}</b><p>${t("voice.back.body")}. ${t("voice.back.cost")}.</p>${!auto ? `<div class="fix">${btn(t("manual.go"), { small: true, go: "talk-manual" })}</div>` : set ? "" : `<div class="fix">${btn(t("setup.go"), { small: true, go: "talk-run" })}</div><p class="hint">${t("setup.hint")}</p>`}</div>${set ? `<span class="tick">${icon("check", 22)}</span>` : ""}</div>`)}
    ${closed(t("vocal.title"), `<p>${t("vocal.body")}</p>${state === "vocal-wait" ? waiting(t("ob.pair.waiting")) : `<div class="fix">${btn(t("vocal.go"), { small: true, go: "talk-vocal-wait" })}</div>`}`, vocal)}
    ${closed(t("talk.help"), `<p>${t("talk.help.body")} ${t("voice.idle")}</p>`, help)}`, { over });
}
/** While the app taps in Settings, Settings is in front, not us. Nothing of iOS is drawn here: this page is not one of the app’s. */
const away = () => `${statusBar()}<div class="elsewhere"><div class="emblem"><span>${icon("settings", 60)}</span></div><p>${t("setup.away")}</p></div><div class="foot"></div>`;

// ---------- 4 · Settings: what is left ----------
/** One list of languages, each in its own words. The app changes at once; the choice is the app's own, not the iPhone's. */
const languageSheet = (back) => sheet(`<h2>${t("settings.language")}</h2>
  ${card([["en", "English"], ["vi", "Tiếng Việt"]].map(([code, name]) => `<button class="row bare" data-lang="${code}" data-go="${back}"><div>${name}</div>${code === (lang ? "vi" : "en") ? `<span class="tick">${icon("check", 22)}</span>` : ""}</button>`).join(""))}
  <p class="lead small">${t("lang.note")}</p>`, back);
/** The passcode for AIs. `is`: off, on, stopped (one try failed) or wrong (what was typed can't be used). At most 20 words in view, the rest behind "?". */
const unlockSheet = (is, help) => sheet(help ? ["where", "who", "wrong"].map((k, i) => `<details class="more" name="unlock" ${i ? "" : "open"}><summary>${t(`unlock.help.${k}`)}${icon("chevron_right", 18)}</summary><p>${t(`unlock.help.${k}.body`)}</p></details>`).join("")
  : `<div class="sheet-head"><h2>${t("set.unlock")}</h2><button class="round" data-go="set-unlock-help">?</button></div>
  ${is === "on" ? "" : is === "stopped" ? trouble("fail", "error", t("unlock.stopped")) : trouble("wait", "error", t("unlock.risk"))}
  ${is === "on" ? "" : `<div class="secret">${is === "wrong" ? "•••" : t("unlock.field")}</div>`}
  ${is === "stopped" ? "" : `<p class="lead small ${is === "wrong" ? "bad" : ""}">${t(is === "wrong" ? "unlock.digits" : "unlock.body")}</p>`}
  ${is === "on" ? "" : is === "off" ? btn(t("unlock.save"), { kind: "primary off" }) : main(t("unlock.save"), "set-unlocks")}
  ${is === "on" || is === "stopped" ? `<button class="btn plain bad" data-go="set">${t("unlock.remove")}</button>` : ""}`, help ? "set-unlock" : is === "on" ? "set-unlocks" : "set");
function settings({ keep, kept = "24h", langs, unlock, unlocks = "off", help } = {}) {
  return root("settings", t("settings.title"), `
    ${section("settings.general")}
    ${card(row("language", t("settings.language"), { value: t("settings.language.value"), more: "updown", go: "set-lang" }) + row("image", t("pics.title"), { value: t(`pics.${kept}`), more: "updown", go: "set-keep" }))}
    ${section("set.phone")}
    ${card(row("phonelink_setup", t("settings.pairAgain"), { go: "set-pair" }) + row("lock_open", t("set.unlock"), { value: t(`set.unlock.${unlocks}`), more: "updown", go: `set-unlock${{ on: "-on", stopped: "-stopped" }[unlocks] ?? ""}` }) + row("checklist", t("settings.setup.ios"), { go: "ob-welcome" }))}
    ${section("settings.about")}
    ${card(row("privacy_tip", t("settings.privacy"), { go: "set-privacy" }) + row("description", t("settings.licences"), {}))}
    <p class="after centre">${t("settings.version")} 1.0</p>`, { over: keep ? keepSheet(kept, "set") : langs ? languageSheet("set") : unlock ? unlockSheet(unlock, help) : "" });
}
const privacy = () => inner("settings", bar("", { to: "set" }), `<div class="head2"><h1>${t("settings.privacy")}</h1></div>` + card(row("forum", t("settings.privacy.screen.ios"), { more: "" }) + row("smartphone", t("privacy.history"), { more: "" }) + row("lock", t("settings.privacy.relay.ios"), { more: "" })));
