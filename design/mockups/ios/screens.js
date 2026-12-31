// The parts every screen is made of, and the app after setup: Control, History, AI, Talk to AI, Settings. iPhone.
// Each screen is a template over ../copy.js (made from copy.json). `lang` 0 English, 1 Vietnamese. Setup and the moment an AI connects: setup.js. The list of states: states.js.
let lang = 0;

const HOST = "mcp.unhand.dev";
const KEYED = `${HOST}/mcp/…2m9q`; // the address with the key, the way the app shows it
const PAGE = () => (lang ? "Chế độ nhà phát triển" : "Developer Mode"); // iOS's own name for that page
const SHOTS = "../shots/"; // real screenshots
const esc = (s) => String(s).replace(/[&<]/g, (c) => ({ "&": "&amp;", "<": "&lt;" })[c]);
/** English has a row of its own for one ("1 hour"), the third of copy.js. */
const t = (key, values = {}) => esc((!lang && values.n === 1 && COPY[key]?.[2]) || (COPY[key]?.[lang] ?? `?${key}?`)).replaceAll(" › ", "\u00a0› ").replace(/{(\w+)}/g, (_, k) => values[k] ?? { ai: "ChatGPT", keep: time(USUAL[0]), page: PAGE(), version: "26.4", host: HOST }[k] ?? `{${k}}`);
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
const helpBtn = (go) => `<button class="round q" data-go="${go}" aria-label="${t("common.help")}">?</button>`;
/** The main button, and "?" beside it where there is something to ask. */
const act = (button, help) => (help ? `<div class="act">${button}${helpBtn(help)}</div>` : button);
/** What "?" opens: questions only; a tap opens the answer and closes the one before. `more`: a button for what somebody came here to do. */
const helpSheet = (shut, items, more = "") => sheet(`<div class="qas">${items.map(([title, body]) => `<details class="more" name="q"><summary>${title}${icon("chevron_right", 18)}</summary><p>${body}</p></details>`).join("")}</div>${more}`, shut);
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
  const zone = check === "idle" ? btn(t("home.test.ios"), { go: "ctl-checking", kind: "zone" })
    : check ? `<button class="btn zone aim ${check === "hit" ? "hit" : ""}"><i></i>${t(check === "hit" ? "test.pressed" : "test.target.ios")}</button>` : "";
  const hero = `<div class="hero-head">${t("home.control")}${toggle(on, on ? "ctl-off" : "ctl-ready")}</div>
    <div class="hero-state">${node(kind)}<p class="state ${kind === "passed" ? "live" : kind}">${t(state)}</p>${stamp ? `<span class="stamp">${t(stamp)}</span>` : ""}</div>
    ${body ? `<p class="say ${body === "control.keep" || check ? "two" : on && !fix ? "do" : ""}">${t(body)}</p>` : ""}${broken ? legs(broken) : ""}
    ${fix ? btn(t(fix[0]), { go: fix[1], kind: fix[2] ?? "primary" }) : ""}${zone}`;
  return root("control", t(h1), `${top}${card(hero, "hero")}
    ${last ? `${section("home.last.title")}${card(talkRow(TALKS()[0], 0))}` : ""}`, { badge, over });
}
/** On mobile data: the shortcut turns Airplane Mode on for a moment, and that would end a call. */
const callAlert = () => alertBox(t("reconnect.call"), t("reconnect.go.body"), [[t("common.cancel"), "", "ctl-wifi-go"], [t("reconnect.go"), "bad", "ctl-ready"]]);
const finishCard = () => card(`<p>${t("ai.none")}</p>${btn(t("home.finish.go"), { kind: "primary", go: "ob-add" })}`, "todo");

// ---------- 2 · History: conversations, their steps, and the screenshots in them ----------
const TALKS = () => [
  [say("Find a café that’s open now", "Tìm quán cà phê đang mở cửa"), "ChatGPT", say("5 minutes ago", "5 phút trước"), 7, 1],
  [say("Read the latest notifications", "Đọc các thông báo mới nhất"), "Claude", say("yesterday", "hôm qua"), 6, 0],
  [say("Turn on dark mode", "Bật giao diện tối"), "ChatGPT", say("yesterday", "hôm qua"), 4, 0],
  [say("Look up train times to the airport for tomorrow morning", "Xem giờ tàu ra sân bay sáng mai"), "Gemini", say("2 days ago", "2 ngày trước"), 19, 0],
  [say("Check the weather for Saturday", "Xem thời tiết thứ Bảy"), "ChatGPT", say("3 days ago", "3 ngày trước"), 5, 0],
  [say("Add milk to the shopping list", "Thêm sữa vào danh sách mua đồ"), "Claude", say("last week", "tuần trước"), 8, 0],
];
const talkRow = ([title, client, when, n, failed], i) => `<button class="row bare" data-go="${i ? "conv-gone" : "conv"}"><div><b class="two">${title}</b><p>${client} · ${when} · ${t("history.steps", { n })}${failed ? ` · ${t("history.failed", { n: failed })}` : ""}</p></div><span class="more">${icon("chevron_right", 20)}</span></button>`;
/** Where the screenshots are, the rule about them stands, with the way to change it. */
const rule = (keep = USUAL[0]) => `${t("pics.rule", { keep: time(keep) })} <u data-go="his-keep${kept(keep)}">${t("pics.change")}</u>`;
// How long screenshots stay, in hours: one of the usual three, or any time on the wheel, from 1 hour to 47 and from 2 days to 90.
const USUAL = [24, 7 * 24, 30 * 24], OWN_TIME = 3, WHEEL = [...Array(47).keys()].map((i) => i + 1).concat([...Array(89).keys()].map((i) => (i + 2) * 24));
const time = (hours) => (hours < 48 ? t("pics.hours", { n: hours }) : t("pics.days", { n: hours / 24 }));
/** The end of the id of a state in which that time is chosen. */
const kept = (hours) => ({ [USUAL[1]]: "-7d", [OWN_TIME]: "-3h" })[hours] ?? "";
const TICK = () => `<span class="tick">${icon("check", 22)}</span>`;
const keepList = (now, back) => card(USUAL.map((k) => `<button class="row bare" data-go="${back}${kept(k)}"><div>${time(k)}</div>${k === now ? TICK() : ""}</button>`).join("")
  + `<button class="row bare" data-go="${back}-keep-custom"><div>${t("pics.custom")}</div>${USUAL.includes(now) ? "" : `<span class="value">${time(now)}</span>${TICK()}`}</button>`);
/** In place of the list. iOS's own wheel; it starts at the time that is chosen now. */
const keepWheel = (back, at = OWN_TIME) => `<div class="wheel">${[-3, -2, -1, 0, 1, 2, 3].map((d) => { const hours = WHEEL[WHEEL.indexOf(at) + d]; return `<span class="${d ? `far${Math.abs(d)}` : "on"}">${hours ? time(hours) : ""}</span>`; }).join("")}</div>${main(t("common.done"), `${back}${kept(at)}`)}`;
const keepSheet = (now, back, custom) => sheet(`<h2>${t("pics.title")}</h2><p class="lead">${t("pics.body")}</p>
  ${custom ? keepWheel(back) : keepList(now, back)}`, `${back}${kept(now)}`);
function historyTab({ empty, swiped, menu, ask, keep, now = USUAL[0] } = {}) {
  const list = TALKS();
  const body = empty ? `<div class="blank"><b>${t("history.empty")}</b><p>${t("home.recent.empty")}</p></div>`
    : `${card(list.map((c, i) => (swiped && i === 1 ? `<div class="undersheet"><button class="trash" data-go="his">${icon("delete", 21)}</button><div class="swiped">${talkRow(c, i)}</div></div>` : talkRow(c, i))).join(""))}
      <p class="after">${t("history.onPhone.ios")} ${rule(now)}</p>`;
  const over = ask ? alertBox(t("history.deleteAll.ask"), t("history.deleteAll.body", { n: list.length }), [[t("common.cancel"), "", "his"], [t("history.deleteAll"), "bad", "his-empty"]])
    : menu ? `<div class="over clear" data-go="his"><div class="menu" data-stay><button data-go="his-keep">${t("pics.title")}<span>${time(now)}</span></button><button class="bad" data-go="his-delete">${t("history.deleteAll")}${icon("delete", 20)}</button></div></div>`
    : keep ? keepSheet(now, "his", keep === "custom") : "";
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
/** A real picture of a screen that isn't ours, or a few to swipe, in a soft panel. Each holds one thing to tap and is cut close around it.
    [kind, file, the sentence below (copy key), frame around what to tap as left, top, right, bottom in % of the whole picture per language, top of the cut in %].
    `span`: how much of the screenshot's height is in view, in %. Where there is less room it is cut shorter, around what to tap
    (`--ar`: its width by its height, `--mid`: the middle of the frame, as a part of its height). */
const SHOT = { ios: 2556 / 1178, web: 844 / 390 };
const photo = (span, ...list) => `<div class="ob-art single" style="--ar:${100 / (SHOT[list[0][0]] * span)}"><div class="reel">${list.map(([kind, file, , mark, start = 0]) => {
  const from = start[lang ? "vi" : "en"] ?? start;
  const [x, y, x2, y2] = mark[lang ? "vi" : "en"] ?? mark.en, ratio = SHOT[kind], top = Math.max(0, Math.min(from, 100 - span));
  return `<figure><div class="cut"><div class="pic" style="--mid:${((y + y2) / 2 - top) / span}"><img src="${SHOTS}${kind}/${kind === "web" ? "" : lang ? "vi/" : "en/"}${file}.webp" style="margin-top:${-top * ratio}%" alt=""><i class="mark" style="left:${x}%;top:${((y - top) / span) * 100}%;width:${x2 - x}%;height:${((y2 - y) / span) * 100}%"></i></div></div></figure>`;
}).join("")}</div>${list.length > 1 ? `<div class="dots">${list.map((_, i) => `<i class="${i ? "" : "on"}"></i>`).join("")}</div>` : ""}</div>`;
/** The sentence of each picture; only that of the one in view shows. */
const said = (...texts) => `<div class="said">${texts.map((text) => `<p class="lead">${text}</p>`).join("")}</div>`;
/** What came of it, large: it worked, it did not, or something is needed first. */
const bigMark = (kind = "passed", glyph = { passed: "check", fail: "close" }[kind]) => `<div class="ob-art fill mark-stage"><span class="bigmark ${kind}">${icon(glyph, 52)}</span></div>`;
const pairRow = (key, value) => `<div class="row bare"><div class="kv"><span>${t(key)}</span><span>${value}</span></div></div>`;

// Who can get in. Signed in: the phone holds its token and can take it away. With the key: it holds the address, like everyone who has it.
const USERS = () => [
  ["chatgpt", "ChatGPT", say("5 minutes ago", "5 phút trước"), "chatgpt.com", say("30 Dec 2026", "30 thg 12, 2026")],
  ["key", "DeskHelper", say("yesterday", "hôm qua")],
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
/** The address with the key: the same sheet wherever it opens. `rest`: what only the AI tab offers. */
const keySheet = (go, shut, copied, rest = "") => sheet(`<h2>${t("ai.keyAddress")}</h2><div class="address">${KEYED}</div><p class="lead">${t("key.how")}</p>${trouble("wait", "error", t("key.warn"))}
  ${main(copied ? t("common.copied") : t("home.address.copy.ios"), go, copied ? "check" : "content_copy")}${rest}`, shut);
function ai({ none, off, relay, address, copied, ask, badge, who, leave, gone } = {}) {
  const over = ask ? alertBox(t("settings.changeAddress.ask"), t("settings.changeAddress.body"), [[t("common.cancel"), "", "ai-address"], [t("settings.changeAddress"), "bad", "ai"]])
    : leave ? alertBox(t("signin.remove.ask", { ai: "ChatGPT" }), t("signin.remove.body"), [[t("common.cancel"), "", "ai-chatgpt"], [t("signin.remove.go"), "bad", "ai-removed"]])
    : who ? userSheet(who)
    : address ? keySheet("ai-address-copied", "ai", copied, `${btn(t("home.address.share.ios"), { glyph: "share" })}<button class="btn plain bad" data-go="ai-change">${t("settings.changeAddress")}</button>`) : "";
  const line = off ? ["", "", "mcp.off.body.ios"] : relay ? ["busy", "mcp.connecting.ios", "mcp.connecting.body"] : []; // off: the switch says it
  return root("ai", t("home.node.ai"), `
    ${none ? `<div class="blank left"><p>${t("ai.none")}</p>${main(t("home.finish.go"), "add")}</div>`
      : `${section("ai.can")}${card(USERS().filter(([k]) => !(gone && k === "chatgpt")).map(([k, name, used]) => row("", `<b>${name}</b>`, { value: used, go: `ai-${k}` })).join("") + row("", t("ai.addMore"), { go: "add", more: "add_circle" }))}
        ${card(row("graphic_eq", `<b>${t("home.talk")}</b>`, { sub: t("home.talk.body"), go: "talk" }))}`}
    ${section("settings.connection")}
    ${card(`<div class="row"><div><b>${t("mcp.allow")}</b>${line[1] ? `<p class="state ${line[0]}">${t(line[1])}</p>` : ""}${line[2] ? `<p>${t(line[2])}</p>` : ""}</div>${toggle(!off, off ? "ai" : "ai-off")}</div>${relay ? `<div class="row-fix">${btn(t("mcp.again"), { small: true, go: "ai" })}</div>` : ""}`
      + row("", t("ai.keyAddress"), { sub: t("ai.key.too"), go: "ai-address" }))}`, { over, badge });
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
    ${main(t("talk.go"), undefined, "graphic_eq")}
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
const unlockSheet = (is, help) => help ? helpSheet("set-unlock", ["where", "who", "wrong"].map((k) => [t(`unlock.help.${k}`), t(`unlock.help.${k}.body`)])) : sheet(`<div class="sheet-head"><h2>${t("set.unlock")}</h2>${helpBtn("set-unlock-help")}</div>
  ${is === "on" ? "" : is === "stopped" ? trouble("fail", "error", t("unlock.stopped")) : trouble("", "lock", t("unlock.risk"))}
  ${is === "on" ? "" : `<div class="secret">${is === "wrong" ? "•••" : t("unlock.field")}</div>`}
  ${is === "stopped" ? "" : `<p class="lead small ${is === "wrong" ? "bad" : ""}">${t(is === "wrong" ? "unlock.digits" : "unlock.body")}</p>`}
  ${is === "on" ? "" : is === "off" ? btn(t("unlock.save"), { kind: "primary off" }) : main(t("unlock.save"), "set-unlocks")}
  ${is === "on" || is === "stopped" ? `<button class="btn plain bad" data-go="set">${t("unlock.remove")}</button>` : ""}`, is === "on" ? "set-unlocks" : "set");
function settings({ keep, now = USUAL[0], langs, unlock, unlocks = "off", help } = {}) {
  return root("settings", t("settings.title"), `
    ${section("settings.general")}
    ${card(row("language", t("settings.language"), { value: t("settings.language.value"), more: "updown", go: "set-lang" }) + row("image", t("pics.title"), { value: time(now), more: "updown", go: `set-keep${kept(now)}` }))}
    ${section("set.phone")}
    ${card(row("phonelink_setup", t("settings.pairAgain"), { go: "set-pair" }) + row("lock_open", t("set.unlock"), { value: t(`set.unlock.${unlocks}`), more: "updown", go: `set-unlock${{ on: "-on", stopped: "-stopped" }[unlocks] ?? ""}` }) + row("checklist", t("settings.setup.ios"), { go: "ob-welcome" }))}
    ${section("settings.about")}
    ${card(row("privacy_tip", t("settings.privacy"), { go: "set-privacy" }) + row("description", t("settings.licences"), {}))}
    <p class="after centre">${t("settings.version")} 1.0</p>`, { over: keep ? keepSheet(now, "set", keep === "custom") : langs ? languageSheet("set") : unlock ? unlockSheet(unlock, help) : "" });
}
const privacy = () => inner("settings", bar("", { to: "set" }), `<div class="head2"><h1>${t("settings.privacy")}</h1></div>` + card(row("forum", t("settings.privacy.screen.ios"), { more: "" }) + row("smartphone", t("privacy.history"), { more: "" }) + row("lock", t("settings.privacy.relay.ios"), { more: "" })));
