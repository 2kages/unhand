// The Android app, and the iPhone app as it was before the redesign: the site's pictures (site/build.mjs) still use those iPhone screens.
// The iPhone app of today is in ios/. The old screens go in a step of their own, once the site has its new style.
// Every screen is a template over copy.js. `os` is "ios" or "android", `lang` 0 English, 1 Vietnamese.
let os = "ios", lang = 0;

const HOST = "mcp.unhand.dev";
const ADDRESS = `https://${HOST}/mcp/`;
const esc = (s) => String(s).replace(/[&<]/g, (c) => ({ "&": "&amp;", "<": "&lt;" })[c]);
const t = (key, values = {}) => esc(COPY[key]?.[lang] ?? `?${key}?`).replace(/{(\w+)}/g, (_, k) => values[k] ?? { host: HOST, page: page(), ai: "ChatGPT" }[k] ?? `{${k}}`);
const page = () => (lang ? "Chế độ nhà phát triển" : "Developer Mode");
const say = (en, vi) => esc(lang ? vi : en); // sample data and other apps, not our copy
const icon = (name, size = 20) => `<svg width="${size}" height="${size}" viewBox="0 -960 960 960"><path d="${ICONS[name]}"/></svg>`;
const ios = () => os === "ios";

// ---------- parts ----------
const GLYPH = { passed: () => icon("check", 16), fail: () => icon("close", 15), wait: () => "!", unknown: () => "?" };
const node = (kind, inside) => `<span class="node"><i class="${kind}">${inside ?? GLYPH[kind]?.() ?? ""}</i></span>`;
/** One part of the line. above, below: "live", "cut", "plain" or "none". */
const part = (above, mark, below, body) => `<div class="part"><div class="rail"><i class="seg top ${above}"></i>${mark}<i class="seg bottom ${below}"></i></div><div>${body}</div></div>`;
const btn = (text, { kind = "", go, small, glyph } = {}) => `<button class="btn ${kind} ${small ? "small" : ""}" ${go ? `data-go="${go}"` : ""}>${glyph ? icon(glyph, 18) : ""}${text}</button>`;
const fix = (text, go) => `<div class="fix">${btn(text, { small: true, go })}</div>`;
const note = (kind, glyph, title, text, extra = "") => `<div class="note ${kind}">${icon(glyph, 18)}<div>${title ? `<b>${title}</b>` : ""}${text}${extra}</div></div>`;
const row = (glyph, title, { sub, value, go, more = "chevron_right", cls = "" } = {}) => `<button class="row ${cls} ${glyph ? "" : "bare"}" ${go ? `data-go="${go}"` : ""}>${glyph ? icon(glyph) : ""}<div>${title}${sub ? `<p>${sub}</p>` : ""}</div>${value ? `<span class="value">${value}</span>` : ""}${more ? `<span class="more">${icon(more, 20)}</span>` : ""}</button>`;
const card = (inside, cls = "") => `<div class="card ${cls}">${inside}</div>`;
const section = (key) => `<div class="section">${t(key)}</div>`;

const alertBox = (title, text, choices, { system } = {}) => `<div class="over"><div class="alert ${system ? "system" : ""}"><h2>${title}</h2><p>${text}</p><div class="choices">${choices.map(([label, cls = "", go]) => `<button class="${cls}" ${go ? `data-go="${go}"` : ""}>${label}</button>`).join("")}</div></div></div>`;

const statusBar = () => `<div class="status"><span>${ios() ? "9:41" : "9:41"}</span><span>${icon("signal_cellular_alt", 17)}${icon("wifi", 17)}${icon("battery_full", 20)}</span></div>`;
const frame = (bar, body, { dock = "", over = "" } = {}) => `${statusBar()}${bar}<div class="scroll" style="${dock ? "" : "flex:1"}">${body}</div>${dock ? `<div class="dock">${dock}</div>` : ""}<div class="foot"></div>${over}`;
const back = (go = "home-ready") => `<button class="round" data-go="${go}">${icon(ios() ? "chevron_left" : "arrow_back", ios() ? 26 : 24)}</button>`;
const bar = (title, { to, right = `<span class="gap"></span>`, sub } = {}) => `<div class="bar">${back(to)}<div class="mid">${title}${sub ? `<small>${sub}</small>` : ""}</div>${right}</div>`;
const WORDMARK = { light: "../brand/wordmark-light.svg", dark: "../brand/wordmark-dark.svg" };
const brand = () => `<div class="brand"><img class="wm" src="${WORDMARK[document.documentElement.dataset.mode ?? "light"]}" alt="Unhand" height="${ios() ? 26 : 25}"></div>`;

// ---------- the line on Home ----------
const CONTROL = {
  ready: () => ["live", "control.ready"],
  battery: () => ["live", "control.ready"],
  off: () => ["off", "control.off", "control.off.body"],
  starting: () => ["busy", "control.starting"],
  asking: () => ["busy", "control.starting", "control.asking"],
  loading: () => ["busy", "control.loading", "control.loading.body"],
  airplane: () => ["live", "control.airplane", "control.airplane.body"],
  wifi: () => ["wait", "control.wifi", "why.mobile-data"],
  pairAgain: () => ["wait", "control.pairAgain", "why.pairing-rejected", ["settings.pairAgain", "ob-pair"]],
  vpn: () => ["fail", "control.problem", "why.vpn", ["common.retry", "home-starting"]],
  refused: () => ["fail", "control.problem", "why.vpn-refused", ["common.retry", "home-asking"]],
  download: () => ["fail", "control.problem", "why.download", ["common.retry", "home-loading"]],
  restart: () => ["fail", "control.problem", "why.restart-needed", ["common.retry", "home-starting"]],
  service: () => ["fail", "control.unreachable", "why.pairing-service-not-found", ["common.retry", "home-starting"]],
  access: () => ["wait", "control.access", "control.access.body", ["a.access.go", "ob-access"]],
};
const MCP = {
  on: ["live", "mcp.on"], off: ["off", "mcp.off", "mcp.off.body"], waitControl: ["off", "mcp.waitControl"],
  waitNetwork: ["busy", "mcp.waitNetwork"], connecting: ["busy", "mcp.connecting"],
};
const stateText = ([kind, title, body, button]) => `<p class="state ${kind}">${t(title)}</p>${body ? `<p class="say">${t(body)}</p>` : ""}${button ? fix(t(button[0]), button[1]) : ""}`;
const toggle = (isOn, go) => `<span class="switch ${isOn ? "on" : ""}" data-go="${go}"></span>`;
const addressCard = (copied) => `<div class="address">${ADDRESS.slice(8, 27)}…${"2m9q"}</div>
  <div class="copyrow">${btn(copied ? t("common.copied") : t("home.address.copy"), { small: true, glyph: copied ? "check" : "content_copy", go: "home-copied" })}<button class="circle">${icon("share", 19)}</button></div>
  <p class="warn">${t("home.address.warn")}</p>`;

function theLine(control, mcp, copied) {
  const c = CONTROL[control](), m = MCP[mcp];
  const [first, second] = [c[0] === "live", c[0] === "live" && m[0] === "live"].map((is) => (is ? "live" : "cut"));
  return card(`<div style="padding:4px 16px 18px">
    ${part("none", node("end", icon("smartphone", 20)), first, `<div class="end-name">${t(ios() ? "home.node.phone.ios" : "home.node.phone.android")}</div>`)}
    ${part(first, node(c[0]), second, `<div class="head">${t("home.control")}${toggle(control !== "off", control === "off" ? "home-ready" : "home-paused")}</div>${stateText(c)}${control === "battery" ? `<div style="margin-top:10px">${note("wait", "battery_charging_full", "", t("control.battery"), fix(t("a.battery.go"), "ob-battery"))}</div>` : ""}`)}
    ${part(second, node(m[0]), second, `<div class="head">${t("home.mcp")}${toggle(mcp !== "off", mcp === "off" ? "home-ready" : "home-mcp-off")}</div>${stateText(m)}`)}
    ${part(second, node("end", icon("forum", 20)), "none", `<div class="end-name">${t("home.node.ai")}</div><div style="margin-top:6px">${addressCard(copied)}</div>`)}
  </div>`);
}

const TALKS = () => [
  [say("Find a café that’s open now", "Tìm quán cà phê đang mở cửa"), "ChatGPT", say("5 minutes ago", "5 phút trước"), 12, 0],
  [say("Read the latest notifications", "Đọc các thông báo mới nhất"), "Claude Code", say("yesterday", "hôm qua"), 6, 0],
  [say("Turn on dark mode", "Bật giao diện tối"), "ChatGPT", say("yesterday", "hôm qua"), 4, 1],
  [say("Look up train times to the airport for tomorrow morning", "Xem giờ tàu ra sân bay sáng mai"), "Codex", say("2 days ago", "2 ngày trước"), 19, 0],
  [say("Check the weather for Saturday", "Xem thời tiết thứ Bảy"), "ChatGPT", say("3 days ago", "3 ngày trước"), 5, 0],
  [say("Add milk to the shopping list", "Thêm sữa vào danh sách mua đồ"), "Claude Code", say("last week", "tuần trước"), 8, 0],
  [say("Set an alarm for 6:30", "Đặt báo thức 6:30"), "ChatGPT", say("last week", "tuần trước"), 5, 0],
];
const count = (key, n) => (lang === 0 && n === 1 ? esc(COPY[key][2]).replace("{n}", n) : t(key, { n }));
const talkRow = ([title, client, when, calls, failed]) => `<button class="row bare" data-go="conversation"><div><b class="two">${title}</b><p>${client} · ${when} · ${count("history.calls", calls)}${failed ? ` · <span class="bad">${t("history.failed", { n: failed })}</span>` : ""}</p></div><span class="more">${icon("chevron_right", 20)}</span></button>`;

function home({ sentence = `home.live.${os}`, control = "ready", mcp = "on", copied, finish, empty, over, open } = {}) {
  open ??= control === "ready" || control === "battery" || control === "airplane";
  const canTest = open && mcp !== "off";
  return frame(`<div class="bar">${brand()}<button class="round" data-go="settings">${icon("settings", 23)}</button></div>`, `
    <h1 style="padding:6px 0 6px">${t(sentence)}</h1>
    ${finish ? card(row("checklist", `<b>${t("home.finish")}</b>`, { sub: t("home.finish.body", { step: t("home.finish.connect") }), go: "ob-connect" })) : ""}
    ${theLine(control, mcp, copied)}
    ${card(row("graphic_eq", `<b>${t("home.talk")}</b>`, { sub: t("home.talk.body"), more: "arrow_outward", go: ios() ? undefined : "talk-listening" }) + (ios() ? row("record_voice_over", t("home.talk.setup"), { go: "voice" }) : ""))}
    ${card(row("add_circle", t("home.guide"), { go: "guide" }) + row("touch_app", t("home.test"), { go: canTest ? "test-running" : undefined, cls: canTest ? "" : "dim" }))}
    ${section("home.recent")}
    ${card(empty ? `<div class="pad lead">${t("home.recent.empty")}</div>` : TALKS().slice(0, 5).map(talkRow).join("") + row("", t("home.recent.all", { n: 7 }), { go: "history" }))}
  `, { over });
}

// ---------- onboarding: a drawing, a title, a button ----------
const STEPS = { ios: 5, android: 5 };
const progress = (now) => `<div class="steps">${Array.from({ length: STEPS[os] }, (_, i) => `${i ? `<u class="${i < now ? "done" : ""}"></u>` : ""}<i class="${i + 1 < now ? "done" : i + 1 === now ? "now" : ""}"></i>`).join("")}</div>`;
const obBar = (step, to, later) => `<div class="bar">${to ? back(to) : `<span class="gap"></span>`}${step ? progress(step) : `<div class="mid"></div>`}${later ? `<button class="pill" data-go="${later}">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>`;
const intro = (title, body) => `<div class="intro"><h1 class="display">${title}</h1>${body ? `<p class="lead">${body}</p>` : ""}</div>`;
const main = (text, go, cls = "") => btn(text, { kind: `primary ${cls}`, go });
const quiet = (text, go) => btn(text, { kind: "plain", go });
const busyMain = () => `<button class="btn primary">${`<span class="node"><i class="busy" style="border-color:color-mix(in srgb,var(--on-ink) 30%,transparent);border-top-color:var(--on-ink)"></i></span>`}</button>`;
/** One page of the setup: the drawing takes the room that is left, the words stay few. `top`: a note when something went wrong. */
const obPage = ({ step, back: to, later, bar: own, top = "", art = "", title, body, extra = "", dock = "", over = "" }) =>
  `${statusBar()}${own ?? obBar(step, to, later)}<div class="scroll ob">${top}${art}${intro(title, body)}${extra}</div><div class="dock">${dock}</div><div class="foot"></div>${over}`;

// What the owner is about to see outside of this app, drawn in the order in which it comes.
/** Ours in a drawing, besides the dot: a few words that say where or when the pieces below come. */
const at = (key) => ({ caption: t(key) });
/** Several pieces get numbers; one piece stands alone. */
const stage = (...items) => {
  const pieces = items.filter((item) => !item.caption).length, many = pieces > 1;
  let n = 0;
  return `<div class="drawn ob-art n${pieces}">${items.map((item) => (item.caption ? `<p class="at">${item.caption}</p>` : many ? `<div class="piece"><i>${++n}</i><div>${item}</div></div>` : item)).join("")}</div>`;
};
/** A real screenshot of what comes next, cut to the part that matters and shown one at a time; several can be swiped.
    [kind, file, caption, frame around what to tap as left, top, right, bottom in % of the whole picture per language, top of the cut in %]. `missing`: not shot yet. */
const SHOT = { ios: 2556 / 1178, android: 2400 / 1080, web: 844 / 390 }, SPAN = 56;
const shots = (...list) => `<div class="ob-art shots"><div class="reel ${list.length > 1 ? "" : "one"}">${list.map(([kind, file, caption, mark, from = 0], i) => {
  const [x, y, x2, y2] = mark ? mark[lang ? "vi" : "en"] ?? mark.en : [], ratio = SHOT[kind] ?? SHOT.ios;
  const cut = file ? `<img src="shots/${kind}/${kind === "web" ? "" : lang ? "vi/" : "en/"}${file}.webp" style="margin-top:${-from * ratio}%" alt="">${mark ? `<i class="mark" style="left:${x}%;top:${((y - from) / SPAN) * 100}%;width:${x2 - x}%;height:${((y2 - y) / SPAN) * 100}%"></i>` : ""}` : `<p class="missing">${lang ? "Ảnh thật: chờ chụp trên máy" : "Real screenshot: still to be taken"}</p>`;
  return `<figure><div class="cut" style="aspect-ratio:${1 / (ratio * SPAN / 100)}">${cut}</div>${caption ? `<figcaption>${list.length > 1 ? `<i>${i + 1}</i>` : ""}${t(caption)}</figcaption>` : ""}</figure>`;
}).join("")}</div>${list.length > 1 ? `<div class="dots">${list.map((_, i) => `<i class="${i ? "" : "on"}"></i>`).join("")}</div>` : ""}</div>`;
/** Where no real picture exists (a maker whose screens look different, an AI whose page nobody has shot): the same lines, without a picture. */
const lines = (...keys) => `<div class="ob-art lines"><ol>${keys.map((key, i) => `<li><i>${i + 1}</i><span>${t(key)}</span></li>`).join("")}</ol></div>`;
const shown = (plain, ...list) => (plain ? lines(...list.map(([, , caption]) => caption)) : shots(...list));
const SEARCH = ["ios", "settings-search-paste", "shot.search", { en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6] }, 10];
// The system's own things look the way the system draws them (.n-*), never like ours. Only the dot that marks where to tap is ours.
/** A question of the system: [answer, "tap" for the one to choose, "red" as the system shows it]. `list`: one below the other. */
const sysAsk = (text, answers, { list, body, dark, glyph = "" } = {}) => `<div class="n-alert ${list ? "list" : ""} ${dark ? "dark" : ""}">${glyph}${text ? `<b>${text}</b>` : ""}${body ? `<p>${body}</p>` : ""}<div>${answers.map(([label, cls = ""]) => `<span class="${cls}">${label}</span>`).join("")}</div></div>`;
/** iOS marks neither answer about the local network, and Don't Allow for the VPN: Allow is never drawn as the filled one. */
const iosAsk = (key, body) => sysAsk(t(key), [[t("ob.ask.deny")], [t("ob.ask.allow"), "tap"]], { body });
const sysRow = (name, end = "", cls = "") => `<div class="n-row ${cls}"><span>${name}</span>${end}</div>`;
/** Off: the way the owner finds it. */
const sysSwitch = () => `<span class="tap"><span class="n-switch"></span></span>`;
/** Settings' search: a tap on the empty field brings iOS's edit menu, a bubble above its left end. */
const sysSearch = () => `<div class="n-find"><div class="n-menu"><span class="tap">${t("ob.dev.paste")}</span><span>${t("ob.dev.autofill")}</span></div><div class="n-search">${icon("search", 17)}<span>${t("ob.dev.search")}</span>${icon("mic", 17)}</div></div>`;
const sysCode = () => `<div class="n-code"><div>${"<i></i>".repeat(6)}</div><p class="at">${t(ios() ? "ob.code" : "a.restricted.unlock")}</p></div>`;
/** Search, then the result: the way into the page Developer Mode, the same in step 1 and 2. */
const toPage = () => [at("ob.at.settings"), sysSearch(), sysRow(page(), "", "tap")];
const chevron = () => icon("chevron_right", 18);
const heading = (text) => `<p class="heading">${text}</p>`;
// The pages of the AIs are websites: drawn plainly, in their own words.
const entry = (name, end = "", cls = "") => `<div class="entry ${cls}"><span>${name}</span>${end}</div>`;
const value = (text) => `<span class="dimmed">${text}</span>`;
const field = (text) => `<div class="field">${icon("language")}<span>${text}</span></div>`;
/** Buttons to tap one after the other. */
const chain = (...names) => `<div class="keys">${names.map((name) => `<span class="key">${name}</span>`).join(icon("chevron_right", 16))}</div>`;
/** Closed until the owner asks: what only some people need. */
const more = (title, body, open) => `<details class="more" ${open ? "open" : ""}><summary>${title}${icon("chevron_right", 18)}</summary><p>${body}</p></details>`;
const waitingLine = (text) => `<div class="waiting">${node("busy")}<p>${text}</p></div>`;

// Realistic step times: tap and type as measured on an iPhone 14 Plus, open and scroll estimated. The AI also thinks for seconds between steps, see CALLS.
const demo = () => {
  const calls = [["did.open", { app: t("ob.demo.app") }, "2.0"], ["did.tapOn", { name: t("ob.demo.search") }, "1.8"], ["did.type", { text: t("ob.demo.typed") }, "5.8"], ["did.scroll", {}, "1.5"], ["did.tapOn", { name: t("ob.demo.filter") }, "1.8"]];
  return `<div class="demo"><p class="ask">${t("ob.demo.ask")}</p>${calls.map(([key, values, s], i) => part("live", i === 4 ? node("live") : node("dot"), i === 4 ? "none" : "live", `<p>${t(key, values)}</p><span class="stamp">${lang ? s.replace(".", ",") : s} s</span>`)).join("")}</div>`;
};
/** `old`: an iPhone below iOS 27. The only thing that is checked before the owner starts. */
const welcome = (old) => obPage({ bar: `<div class="bar">${brand()}</div>`, art: stage(demo()),
  title: t(old ? "ob.old.title" : "ob.welcome.title"), body: old ? t("ob.old.body", { version: "26.4" }) : t(`ob.welcome.body.${os}`),
  dock: main(t("ob.welcome.start"), old ? undefined : ios() ? "ob-local" : "ob-access-first", old ? "off" : "") + quiet(t("ob.welcome.which"), "guide") });

const inSettings = (help) => waitingLine(t("ob.pair.waiting")) + more(t("ob.pair.missing.title"), t("ob.pair.missing.body"), help);
const pairProblem = (problem) => (problem ? note(problem === "no-wifi" ? "wait" : "fail", problem === "no-wifi" ? "wifi" : "error", "", t(`why.${problem}`)) : "");
/** iOS step 1, first page. iOS shows Developer Mode only once an app offers to pair, and the offer brings iOS's question about the local network.
    So the question has a page of its own, and its button starts the offer. Shown until one offer of ours has been up. */
function local(problem, prompt) {
  const refused = problem === "local-network", noWifi = problem === "no-wifi";
  return obPage({ step: 1, back: "ob-welcome", top: pairProblem(problem), art: shots(["ios", "", "shot.allow"]),
    title: t("ob.local.title"), body: t("ob.local.body"),
    dock: prompt ? busyMain() : refused ? main(t("common.openSettings")) + quiet(t("common.retry"), "ob-local-prompt") : main(t("common.continue"), noWifi ? undefined : "ob-local-prompt", noWifi ? "off" : ""),
    over: prompt ? alertBox(t("ob.pair.ask"), t("sys.localNetwork"), [[t("ob.ask.deny"), "", "ob-local-refused"], [t("ob.ask.allow"), "", "ob-dev"]], { system: true }) : "" });
}
/** iOS step 1. Left out when the app can read that the switch is on. After the restart the app opens on step 2. */
function devMode(mode = "start", { help, why } = {}) {
  const waiting = mode === "waiting";
  return obPage({ step: 1, back: "ob-welcome",
    art: shots(SEARCH, ["ios", "rebuilt-restart-sheet", "shot.dev.restart", { en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7] }, 13], ["ios", "rebuilt-turn-on-alert", "shot.dev.turnOn", { en: [50.5, 57.5, 87, 63.1], vi: [50.5, 59.6, 87, 65.5] }, 16]),
    title: t("ob.dev.title"), body: waiting ? "" : t("ob.dev.body"), extra: waiting ? inSettings(help) : more(t("ob.dev.why.title"), t("ob.dev.why.body"), why),
    dock: main(t("ob.dev.go"), waiting ? "ob-pair" : "ob-dev-waiting") + quiet(t("ob.dev.already"), "ob-pair") });
}
/** iOS step 2. `on`: paired, and the owner went back. `again`: from Settings. */
function pair(mode = "start", problem, { again, help } = {}) {
  const waiting = mode === "waiting", on = mode === "on", local = problem === "local-network", noWifi = problem === "no-wifi";
  return obPage({ step: 2, back: again ? "settings" : "ob-dev", bar: again ? bar(t("settings.pairAgain"), { to: "settings" }) : undefined, top: pairProblem(problem),
    art: shots(SEARCH, ["ios", "rebuilt-developer-mode-on", "shot.pair.row", { en: [5, 39.3, 95, 45.2] }, 2]),
    title: t(on ? "ob.pair.on" : "ob.pair.title"), body: waiting || on ? "" : t("ob.pair.body"), extra: waiting ? inSettings(help) : "",
    dock: on ? main(t("common.continue"), "ob-vpn") : main(t("common.openSettings"), noWifi || local ? undefined : waiting ? "ob-vpn" : "ob-pair-waiting", noWifi ? "off" : "") + (local ? quiet(t("common.retry"), "ob-pair") : "") });
}
const vpn = (problem, { prompt, other } = {}) => obPage({ step: 3, back: "ob-pair", top: problem ? note("fail", "error", "", t(problem)) : "", art: shots(["ios", "", "shot.allow"]),
  title: t("ob.vpn.title"), body: t("ob.vpn.body"), extra: more(t("ob.vpn.other.title"), t("ob.vpn.other.body"), other),
  dock: prompt ? busyMain() : main(t(problem ? "common.retry" : "ob.vpn.go"), "ob-vpn-prompt"),
  over: prompt ? alertBox(t("ob.vpn.ask"), t("ob.vpn.ask.body"), [[t("ob.ask.deny"), "", "ob-vpn-refused"], [t("ob.ask.allow"), "", "ob-start"]], { system: true }) : "" });

/** Getting ready: the first start and the test on one page, with nothing to tap. `at`: the leg that is going on or broken; past the last one it is ready.
    The button is a real one, which VoiceOver and TalkBack can see: the test finds it by reading the screen. */
const READY = () => (ios() ? ["ob.start.vpn", "ob.start.phone", "ob.start.image", "ob.start.test"] : ["ob.start.test"]);
function ready({ at = READY().length - 1, kind = "busy", leg, why, button = "common.retry", go = "ob-test" } = {}) {
  const legs = READY(), done = at >= legs.length, broken = !done && kind !== "busy";
  return obPage({ step: 3, later: "home-finish",
    top: broken ? note(kind, kind === "fail" ? "error" : "info", leg ? t(leg) : "", t(why)) : "",
    art: `<div class="drawn ob-art"><div class="target ${done ? "hit" : ""}"><span class="big"></span>${t(done ? "test.pressed" : "test.target")}</div></div>`,
    title: t(done ? `ob.start.ready.${os}` : broken ? "test.failed" : "ob.start.title"), body: done ? t("ob.start.ready.body") : "",
    extra: done || broken ? "" : waitingLine(t(legs[at])), dock: done ? main(t("common.continue"), "ob-connect") : broken && button ? main(t(button), go) : "" });
}

// Known by name only: their logos are not ours to show. [name, is it a chat, the page or the command, what to try if nothing happens]
const AIS = {
  chatgpt: ["ChatGPT", 1, "chatgpt.com/plugins", "at"], claude: ["Claude", 1, "claude.ai", "plus"],
  claudecode: ["Claude Code", 0, `claude mcp add --transport http --scope user phone ${ADDRESS}…2m9q`, "command"], codex: ["Codex", 0, `codex mcp add phone --url ${ADDRESS}…2m9q`, "command"],
  gemini: ["Gemini", 1, "gemini.google.com", "at"], other: ["", 1, "", "other"],
};
/** The list of AIs. They are not equals: the tag at the end of each row says what is true of that one. */
const aiList = (prefix) => `${card(Object.entries(AIS).map(([k, [name]]) => row("", `<b>${name || t("ai.other")}</b>`, { value: t(k === "other" ? "ai.other.body" : `ai.${k}`), go: `${prefix}-${k}` })).join(""), "big")}
  <p class="after">${t("ob.connect.sees")} <u data-go="settings-privacy">${t("settings.privacy")}</u></p>`;
/** The page of each AI, in the words that page shows. ChatGPT's and Claude's we have seen; Gemini's names come from Google's help page.
    Marked with the dot: where the address goes, and what has to be chosen. */
const pasted = () => `<span class="tap">${value(`${HOST.slice(0, 16)}…`)}</span>`;
const ART = {
  chatgpt: () => [at("guide.at"), chain("Add", "Add custom MCP server"), entry("Name", value(t("common.app"))) + entry("Server URL", pasted()) + entry("Authentication", `<span class="tap">${value("No authentication")}</span>`), chain(`${icon("check", 16)}I understand`, "Create as a plugin"), at("guide.chatgpt.install")],
  claude: () => [at("guide.at"), chain("+ Add", "Add custom connector"), `<div class="tap">${field(`${HOST.slice(0, 22)}…`)}</div>` + chain("Continue"), entry("Sign-in method", `<span class="tap">${value("No sign-in")}</span>`) + chain("Add")],
  gemini: () => [at("guide.at"), chain("Settings", "Connected Apps"), heading("Custom apps") + `<div class="tap">${field(`${HOST.slice(0, 22)}…`)}</div>` + chain("Next")],
  other: () => [entry(t("guide.other.field"), pasted()), entry(t("guide.other.auth"), value(t("guide.other.none")))],
};
const addTitle = (ai) => (ai === "other" ? t("guide.title") : t("guide.add", { ai: AIS[ai][0] }));
const choose = () => frame(obBar(4, "ob-test-passed", "home-finish"), `${intro(t("ob.connect.title"))}${aiList("ob-connect")}`);
const guides = () => frame(bar(t("guide.title")), aiList("guide"));
/** Add it to one AI. `copied`: the button has done its part, now the owner says when it is in. `plain`: opened from Home, where nothing follows. */
function connect(ai, { copied, help, plain } = {}) {
  const [name, chat, command] = AIS[ai], values = { ai: name };
  const [first, second] = !chat ? ["guide.command.send", "guide.command.copy"] : ai === "other" ? ["home.address.copy", "guide.computer"] : ["guide.go", "guide.computer"];
  return obPage({ step: 4, back: "ob-connect", later: "home-finish", bar: plain ? bar(t("guide.title"), { to: "guide" }) : undefined,
    art: ai === "chatgpt" ? shots(["web", "add-menu", "shot.gpt.add", { en: [40, 16.6, 94, 21] }], ["web", "form", "shot.gpt.url", { en: [8.5, 48.2, 91.5, 52.8] }, 12], ["web", "form-bottom", "shot.gpt.auth", { en: [8.5, 39.6, 91.5, 44.2] }, 14], ["web", "form-bottom", "shot.gpt.create", { en: [51, 90.6, 92, 95.5] }, 44]) : chat ? lines(...[1, 2, 3].map((n) => `guide.${ai}.${n}`)) : `<div class="drawn ob-art"><div class="cmd">${command}</div></div>`,
    title: chat ? addTitle(ai) : t("guide.command.title"), body: t("guide.secret"), extra: more(t(chat ? "guide.help" : "guide.more"), t(`guide.${ai}.note`), help),
    dock: copied ? main(t("ob.connect.added"), `ob-try-${ai}`) + quiet(t(first, values)) : main(t(first, values), plain ? undefined : ai === "chatgpt" ? "ob-connect-chatgpt-copied" : `ob-try-${ai}`) + quiet(t(second)) });
}
const guide = (ai) => connect(ai, { plain: true });

/** The first request: the page waits until an AI has really called, and then it is the end. */
function firstRequest(ai, { passed, help } = {}) {
  const [name, chat, , kind] = AIS[ai], values = { ai: name };
  const calls = [["did.open", { app: t("ob.demo.app") }, "2.0"], ["did.tapOn", { name: t("ob.demo.search") }, "1.8"], ["did.type", { text: t("ob.demo.typed") }, "5.8"]];
  if (passed) return obPage({ step: 6,
    art: `<div class="drawn ob-art"><div class="won">${node("live")}<span>${name}</span></div><div class="calls">${calls.map(([k, v, s], i) => part(i ? "live" : "none", node("dot"), i < 2 ? "live" : "none", `<div class="kv" style="line-height:24px"><span>${t(k, v)}</span><span class="stamp" style="line-height:24px">${lang ? s.replace(".", ",") : s} s</span></div>`)).join("")}</div></div>`,
    title: t("ob.try.done"), body: t(`ob.done.keep.${os}`), dock: main(t("ob.done.home"), "home-ready") });
  return obPage({ step: 5, back: `ob-connect-${ai}`, later: "home-finish",
    art: `<div class="drawn ob-art"><p class="ask">${t("ob.try.prompt")}</p>${waitingLine(t(name ? "ob.try.waiting" : "ob.try.waiting.other", values))}</div>`,
    title: t(name ? "ob.try.title" : "ob.try.title.other", values), body: t(kind === "command" ? "ob.try.body.computer" : "ob.try.body"),
    extra: more(t("ob.try.help"), `${t(`ob.try.help.${kind}`, values)} ${t("ob.try.help.unlocked")}`, help),
    dock: main(t(chat && name ? "ob.try.go" : "ob.try.copy", values), "ob-try-chatgpt-done") });
}

// ---------- test ----------
const LEGS = () => (ios() ? ["test.leg.vpn", "test.leg.relay", "test.leg.phone", "test.leg.press"] : ["test.leg.access", "test.leg.relay", "test.leg.press"]);
function testBody(mode) {
  const legs = LEGS(), broken = { failed: 1, missed: legs.length - 1 }[mode] ?? -1;
  const kinds = legs.map((_, i) => (mode === "running" ? (i < legs.length - 1 ? "passed" : "busy") : mode === "passed" ? "passed" : i === broken ? "fail" : mode === "failed" && i === legs.length - 1 ? "fail" : "passed"));
  const why = legs.map((_, i) => (mode === "missed" && i === broken ? t("test.missed") : mode === "failed" && i === 1 ? t("mcp.connecting") : mode === "failed" && i === legs.length - 1 ? t("test.blocked") : ""));
  const hit = mode === "passed";
  return `<div class="target ${hit ? "hit" : ""}"><span class="big"></span>${t(hit ? "test.pressed" : "test.target")}</div><p class="after">${t("test.body")}</p>
    ${card(`<div style="padding:4px 16px 12px">${legs.map((k, i) => part(i ? (kinds[i - 1] === "passed" ? "live" : "cut") : "none", node(kinds[i]), i < legs.length - 1 ? (kinds[i] === "passed" ? "live" : "cut") : "none", `<div style="line-height:24px;font-weight:500">${t(k)}</div>${why[i] ? `<p class="say">${why[i]}</p>` : ""}`)).join("")}</div>`)}`;
}
const TITLES = { running: "test.running", passed: "test.passed", failed: "test.failed", missed: "test.failed" };
const test = (mode) => frame(bar(t("test.title")), `<h1 style="padding:6px 0">${t(TITLES[mode])}</h1>${testBody(mode)}${btn(t("common.retry"), { kind: mode === "running" ? "off" : "", go: mode === "running" ? undefined : "test-running" })}`);

// ---------- voice, done ----------
const voiceBody = () => `${card([["siri", "record_voice_over", "battery_full", `<p class="quote" style="margin:4px 0">${t("voice.siri.say")}</p>`], ["back", "vibration", "battery_charging_full", ""], ["vocal", "mic", "mic", ""]].map(([k, glyph, cost, more]) => `<div class="row" style="align-items:flex-start">${icon(glyph)}<div><b>${t(`voice.${k}`)}</b>${more}<p>${t(`voice.${k}.body`)}</p><p style="color:var(${k === "siri" ? "--live" : "--wait"});margin-top:4px">${t(`voice.${k}.cost`)}</p></div></div>`).join(""))}
  <p class="after">${t("voice.measured")}</p>
  ${note("", "add_circle", t("voice.shortcut"), t("voice.shortcut.body"), fix(t("voice.shortcut.open")))}
  ${section("voice.needs")}
  ${card([1, 2, 3].map((n) => row(["smartphone", "touch_app", "lock"][n - 1], t(`voice.needs.${n}`), { more: "" })).join(""))}
  <p class="after">${t("voice.idle")}</p>`;
const voice = () => frame(bar(t("settings.voice")), `${intro(t("voice.title"), t("voice.body")).replace(' class="display"', "")}${voiceBody()}`);
const assistant = () => frame(bar(t("settings.voice")), `${intro(t("voice.title"), t("home.talk.body")).replace(' class="display"', "")}
  ${card(row("record_voice_over", `<b>${t("talk.assistant")}</b>`, { sub: t("talk.assistant.body") }))}${section("voice.needs")}${card([1, 2, 3].map((n) => row(["smartphone", "touch_app", "lock"][n - 1], t(`voice.needs.${n}`), { more: "" })).join(""))}`);
// ---------- Android's own steps ----------
const APP = `<i class="n-app"><svg viewBox="172 152 720 720"><path d="M324 812V420a208 208 0 1 1 208 208" fill="none" stroke="#fff" stroke-width="92" stroke-linecap="round"/><circle cx="532" cy="420" r="92" fill="#00B8A0"/></svg></i>`;
const SHIELD = `<svg class="glyph line" width="20" height="20" viewBox="0 0 24 24"><path d="M12 3 5 6v5c0 4.6 2.9 8.5 7 10 4.1-1.5 7-5.4 7-10V6z"/></svg>`;
const OPEN = `<svg class="line" width="18" height="18" viewBox="0 0 24 24"><path d="M11 5H5v14h14v-6M14 4h6v6M20 4l-9 9"/></svg>`;
/** Unhand in Android's list of services: its icon, the name, and a second line. `grey`: restricted. */
const appRow = (second, cls = "") => `<div class="n-row app ${cls}">${APP}<span><b>Unhand</b><small>${second}</small></span></div>`;
/** Android step 1, the way Android goes: an app that came as a file may be refused at the first try, and can be allowed in App info only after that.
    `first`: Android says the app came as a file, so the refusal is announced. `blocked`: the owner came back and it is still off. */
const access = (on, blocked, first, plain) => (blocked
  ? obPage({ step: 1, back: "ob-welcome", art: shots(["android", "3-app-info", "shot.a.menu", { en: [89, 6.6, 98, 10.8] }], ["android", "4-app-info-menu", "shot.a.unblock", { en: [48, 11.4, 99.5, 18.1], vi: [30, 11.2, 99.5, 18.4] }]),
    title: t("a.restricted.title"), body: t("a.restricted.body"), dock: main(t("a.restricted.go"), "ob-access") + quiet(t("a.restricted.not"), "ob-access") })
  : first ? obPage({ step: 1, back: "ob-welcome", art: shots(["android", "1-list-restricted", "shot.a.app", { en: [4, 32, 78, 38.4] }], ["android", "2-denied", "shot.a.ok", { en: [77, 63, 89, 67.8] }, 22]),
    title: t("a.restricted.first.title"), body: t("a.restricted.first"), dock: main(t("a.access.go"), "ob-access-blocked") })
  : obPage({ step: 1, back: "ob-welcome",
    art: shown(plain, ["android", "6-list", "shot.a.app", { en: [4, 32, 78, 38.4] }], ["android", "7-service-page", "shot.a.switch", { en: [77, 28.4, 93.5, 33.8] }], ["android", "8-full-control", "shot.a.allow", { en: [6, 64.6, 94, 70.4], vi: [6, 67.4, 94, 73.4] }, 19]),
    title: t(on ? "a.access.on" : "a.access.title"), body: on ? "" : t("a.access.body"), dock: on ? main(t("common.continue"), "ob-battery") : main(t("a.access.go"), "ob-access-on") }));
const battery = (on, prompt) => obPage({ step: 2, back: "ob-access", art: shots(["android", "9-background-question", "shot.a.allow", { en: [77, 57.4, 90, 61.8] }, 26]),
  title: t(on ? "a.battery.on" : "a.battery.title"), body: on ? "" : t("a.battery.body"),
  dock: on ? main(t("common.continue"), "ob-test") : main(t("a.battery.go"), "ob-battery-prompt") + quiet(t("a.battery.skip"), "ob-test"),
  over: prompt ? alertBox(say("Let app always run in background?", "Cho phép ứng dụng luôn chạy trong nền?"), say("Allowing Unhand to always run in the background may reduce battery life.", "Việc cho phép Unhand luôn chạy trong nền có thể làm giảm thời lượng pin."), [[say("Deny", "Từ chối"), "", "ob-battery"], [say("Allow", "Cho phép"), "", "ob-battery-on"]]) : "" });

// ---------- history ----------
const history = ({ swiped, ask } = {}) => frame(bar(t("history.title"), { right: `<button class="pill fail" data-go="history-delete">${t("history.deleteAll")}</button>` }), `
  ${card(TALKS().map((c, i) => (swiped && i === 1 ? `<div class="undersheet"><button class="trash" data-go="history">${icon("delete", 21)}</button><div class="swiped">${talkRow(c)}</div></div>` : talkRow(c))).join(""))}
  <p class="after">${t("history.onPhone")}</p>`, { over: ask ? alertBox(t("history.deleteAll.ask"), t("history.deleteAll.body", { n: 7 }), [[t("common.cancel"), "", "history"], [t("history.deleteAll"), "bad", "home-empty"]]) : "" });
const CALLS = () => [
  ["9:36:02", "did.open", { app: say("Maps", "Bản đồ") }, say("Open the map", "Mở bản đồ")],
  ["9:36:08", "did.tapOn", { name: say("Search", "Tìm kiếm") }, say("Start a search", "Bắt đầu tìm")],
  ["9:36:14", "did.type", { text: say("café", "cà phê") }, say("Look for cafés nearby", "Tìm quán gần đây")],
  ["9:36:24", "did.tapOn", { name: say("Open now", "Đang mở cửa") }, say("Only those that are open", "Chỉ lấy quán đang mở"), say("Couldn’t find “Open now”, nothing was tapped.", "Không thấy “Đang mở cửa”, chưa bấm gì.")],
  ["9:36:29", "did.scroll", {}, say("Bring the filters into view", "Kéo tới phần bộ lọc")],
  ["9:36:35", "did.tapOn", { name: say("Open now", "Đang mở cửa") }, say("Only those that are open", "Chỉ lấy quán đang mở")],
  ["9:36:41", "did.screenshot", {}, say("See the results", "Xem kết quả")],
];
const conversation = () => frame(bar("ChatGPT", { to: "history", sub: say("30 Dec 2026, 9:36", "30 thg 12, 2026, 9:36"), right: `<button class="round">${icon("share", 21)}</button>` }), `
  ${card(`<div style="padding:2px 16px 10px">${CALLS().map(([time, key, values, why, error], i, all) => `<div data-go="${error ? "call-error" : "call"}">${part(i ? "" : "none", node("dot" + (error ? " bad" : "")), i < all.length - 1 ? "" : "none", `<div class="kv" style="line-height:24px"><span style="font-weight:500">${t(key, values)}</span><span class="stamp" style="line-height:24px">${time}</span></div><p class="say" style="margin:0">${why}</p>${error ? `<p class="say bad two" style="margin:0">${error}</p>` : ""}`)}</div>`).join("")}</div>`)}`);
const shot = () => `<div class="shot"><i class="road" style="top:120px"></i><i class="road" style="top:210px;rotate:32deg"></i><i class="road" style="top:60px;rotate:74deg;left:60px"></i><i class="pin" style="top:92px;left:120px"></i><i class="pin" style="top:150px;left:230px"></i><div class="search">${say("café", "cà phê")}</div><div class="list"><span>Corner Café<small>${say("Open until 22:00 · 200 m", "Mở tới 22:00 · 200 m")}</small></span><span>Green Bean<small>${say("Open until 21:00 · 450 m", "Mở tới 21:00 · 450 m")}</small></span></div></div>`;
function call(mode) {
  const bad = mode === "error";
  const [tool, sent, answer, did] = bad
    ? ["phone_touch", `action: tap\ntext: ${say("Open now", "Đang mở cửa")}`, say("Couldn’t find “Open now”, nothing was tapped.", "Không thấy “Đang mở cửa”, chưa bấm gì."), t("did.tapOn", { name: say("Open now", "Đang mở cửa") })]
    : ["phone_screenshot", "", say("App: Maps · screen 402x874\n[0] \"café\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295", "App: Bản đồ · screen 402x874\n[0] \"cà phê\" text field @201,37\n[1] \"Corner Café\" button @201,257\n[2] \"Green Bean\" button @201,295"), t("did.screenshot")];
  const pair = (k, v) => `<div class="row bare"><div class="kv"><span>${t(k)}</span><span>${v}</span></div></div>`;
  return frame(bar(did, { to: "conversation" }), `
    ${card(pair("call.at", say("30 Dec 2026, ", "30 thg 12, 2026, ") + (bad ? "9:36:24" : "9:36:41")) + pair("call.took", t("call.seconds", { n: say("0.8", "0,8") })) + pair("call.why", bad ? say("Only those that are open", "Chỉ lấy quán đang mở") : say("See the results", "Xem kết quả")))}
    ${bad ? "" : section("call.picture") + card(mode === "gone" ? `<div class="pad lead">${t("call.picture.gone")}</div>` : shot() + row("share", t("call.picture.share"), { more: "" }))}
    <div class="section">${t("call.sent", { tool: `<span style="font-family:var(--mono)">${tool}</span>` })}</div>${card(`<div class="code">${sent || "–"}</div>`)}
    <div class="section ${bad ? "bad" : ""}">${t(bad ? "call.returnedError" : "call.returned")}</div>${card(`<div class="code">${answer}</div>`)}`);
}

// ---------- settings ----------
const settings = (ask) => frame(bar(t("settings.title")), `
  ${section("settings.connection")}
  ${card(row("sync", t("settings.changeAddress"), { more: "", go: "settings-address" }) + (ios() ? row("phonelink_setup", t("settings.pairAgain"), { go: "pair-again" }) : row("accessibility_new", t("settings.access"), { value: t("settings.on"), more: "arrow_outward" }) + row("battery_charging_full", t("settings.battery"), { value: t("settings.allowed"), more: "arrow_outward" })) + row("checklist", t("settings.setup"), { go: "ob-welcome" }))}
  ${section("settings.general")}
  ${card(row("graphic_eq", t("settings.voice"), { go: ios() ? "voice" : "assistant" }) + row("language", t("settings.language"), { value: t("settings.language.value"), more: "arrow_outward" }))}
  ${section("settings.about")}
  ${card(row("privacy_tip", t("settings.privacy"), { go: "settings-privacy" }) + row("code", t("settings.github"), { more: "arrow_outward" }) + row("description", t("settings.licences"), { go: "settings-licences" }))}
  <p class="after" style="text-align:center;padding-top:12px">${t("settings.version")} 1.0</p>`,
  { over: ask ? alertBox(t("settings.changeAddress.ask"), t("settings.changeAddress.body"), [[t("common.cancel"), "", "settings"], [t("settings.changeAddress"), "bad", "settings"]]) : "" });
const privacy = () => frame(bar(t("settings.privacy"), { to: "settings" }), card(row("forum", t("settings.privacy.screen"), { more: "" }) + row("smartphone", t("settings.privacy.history"), { more: "" }) + row("lock", t("settings.privacy.relay"), { more: "" })));
const licences = () => frame(bar(t("settings.licences"), { to: "settings" }), card((ios()
  ? [["idevice", "MIT"], ["iphone-control", "MIT"], ["Mobile Dive", "Apache 2.0"], ["PhoneDive", "Apache 2.0"], ["Pinky", "Apache 2.0"], ["Freefall", "MIT"], ["Geist", "OFL 1.1"]]
  : [["AndroidX", "Apache 2.0"], ["Material Symbols", "Apache 2.0"], ["Geist", "OFL 1.1"]]).map(([name, licence]) => row("", name, { value: licence })).join("")));

// ---------- on top of other apps (Android) ----------
const stopBar = () => `${statusBar()}<div class="other">${shot()}</div><div class="foot"></div><div class="stopbar" data-go="home-paused">${node("live")}${t("talk.stopBar")}<span class="stop"><i></i>${t("talk.stop")}</span></div>`;
const toast = (key) => `<div class="wall">${statusBar().replace('class="status"', 'class="status" style="color:#fff"')}<div class="toast">${t(key)}</div></div>`;

// ---------- the list ----------
const BOTH = ["ios", "android"], I = ["ios"], A = ["android"];
const SCREENS = [
  ["Onboarding", [
    ["ob-welcome", "Welcome", BOTH, () => welcome()], ["ob-welcome-old", "Welcome: iOS too old", I, () => welcome(true)],
    ["ob-local", "1 The local network, first", I, () => local()], ["ob-local-prompt", "1 iOS asks about the local network", I, () => local(null, true)], ["ob-local-wifi", "1 No Wi-Fi", I, () => local("no-wifi")], ["ob-local-refused", "1 Local network refused", I, () => local("local-network")],
    ["ob-dev", "1 Developer Mode", I, () => devMode()], ["ob-dev-why", "1 Not a developer?", I, () => devMode("start", { why: true })], ["ob-dev-waiting", "1 Back from Settings, no restart yet", I, () => devMode("waiting")], ["ob-dev-waiting-help", "1 Can’t find it", I, () => devMode("waiting", { help: true })],
    ["ob-pair", "2 Pair (after the restart)", I, () => pair()], ["ob-pair-waiting", "2 Pair: waiting", I, () => pair("waiting")], ["ob-pair-waiting-help", "2 Pair: can’t find it", I, () => pair("waiting", null, { help: true })], ["ob-pair-on", "2 Paired (only when you go back)", I, () => pair("on")],
    ["ob-pair-wifi", "2 Pair: no Wi-Fi", I, () => pair("start", "no-wifi")], ["ob-pair-local", "2 Pair: local network turned off", I, () => pair("start", "local-network")], ["ob-pair-stopped", "2 Pair: stopped or timed out", I, () => pair("start", "stopped")],
    ["ob-vpn", "3 Allow the VPN", I, () => vpn()], ["ob-vpn-help", "3 VPN: have another one?", I, () => vpn(null, { other: true })], ["ob-vpn-prompt", "3 VPN: iOS asks", I, () => vpn(null, { prompt: true })], ["ob-vpn-refused", "3 VPN: refused", I, () => vpn("why.vpn-refused")], ["ob-vpn-other", "3 VPN: ours didn’t start", I, () => vpn("why.vpn")],
    ["ob-start", "3 Getting ready: reaching the iPhone", I, () => ready({ at: 1 })], ["ob-start-image", "3 Getting ready: download, only if the package is missing", I, () => ready({ at: 2 })], ["ob-start-download", "3 Download failed", I, () => ready({ at: 2, kind: "fail", why: "why.download", go: "ob-start" })], ["ob-start-restart", "3 Restart needed", I, () => ready({ at: 2, kind: "fail", why: "why.restart-needed", go: "ob-start" })], ["ob-start-service", "3 Service not found", I, () => ready({ at: 1, kind: "fail", why: "why.pairing-service-not-found", go: "ob-start" })], ["ob-start-wifi", "3 On mobile data", I, () => ready({ at: 1, kind: "wait", leg: "control.wifi", why: "why.mobile-data", button: null })], ["ob-start-pair", "3 Pairing rejected", I, () => ready({ at: 1, kind: "wait", why: "why.pairing-rejected", button: "settings.pairAgain", go: "ob-pair" })],
    ["ob-access-first", "1 Accessibility: the app came as a file, Android will refuse once", A, () => access(false, false, true)], ["ob-access", "1 Accessibility", A, () => access()], ["ob-access-lines", "1 Accessibility: a maker whose Settings look different, no picture", A, () => access(false, false, false, true)], ["ob-access-blocked", "1 Accessibility: came back, still off", A, () => access(false, true)], ["ob-access-on", "1 Accessibility: on (only when you go back)", A, () => access(true)], ["ob-battery", "2 Background", A, () => battery()], ["ob-battery-prompt", "2 Background: Android asks", A, () => battery(false, true)], ["ob-battery-on", "2 Background: allowed (only when you go back)", A, () => battery(true)],
    ["ob-test", "3 Getting ready: it taps by itself", BOTH, () => ready()], ["ob-test-passed", "3 Ready", BOTH, () => ready({ at: 9 })], ["ob-test-failed", "3 Relay not reached", BOTH, () => ready({ kind: "fail", leg: "test.leg.relay", why: "mcp.connecting" })], ["ob-test-missed", "3 Missed the button", BOTH, () => ready({ kind: "fail", leg: "test.leg.press", why: "test.missed" })],
    ["ob-connect", "4 Which AI", BOTH, choose], ...Object.keys(AIS).map((ai) => [`ob-connect-${ai}`, `4 Add it: ${AIS[ai][0] || "another AI"}`, BOTH, () => connect(ai)]), ["ob-connect-chatgpt-copied", "4 Add it: after the button", BOTH, () => connect("chatgpt", { copied: true })], ["ob-connect-chatgpt-help", "4 Add it: don’t see this?", BOTH, () => connect("chatgpt", { help: true })],
    ...Object.keys(AIS).map((ai) => [`ob-try-${ai}`, `5 First request: ${AIS[ai][0] || "another AI"}`, BOTH, () => firstRequest(ai)]), ["ob-try-chatgpt-help", "5 Nothing happens?", BOTH, () => firstRequest("chatgpt", { help: true })], ["ob-try-chatgpt-done", "5 It works", BOTH, () => firstRequest("chatgpt", { passed: true })],
  ]],
  ["Home", [
    ["home-ready", "Ready", BOTH, () => home()], ["home-copied", "Address copied", BOTH, () => home({ copied: true })], ["home-paused", "Control off", BOTH, () => home({ sentence: "home.paused", control: "off", mcp: "waitControl" })], ["home-mcp-off", "MCP off", BOTH, () => home({ sentence: "home.closed", mcp: "off" })],
    ["home-starting", "Starting", I, () => home({ sentence: "home.starting", control: "starting", mcp: "waitControl" })], ["home-asking", "iOS asks about the VPN", I, () => home({ sentence: "home.starting", control: "asking", mcp: "waitControl" })], ["home-loading", "Loading Apple’s package", I, () => home({ sentence: "home.starting", control: "loading", mcp: "waitControl" })],
    ["home-relay", "Connecting to the relay", BOTH, () => home({ sentence: "home.relay", mcp: "connecting" })], ["home-offline", "No network", BOTH, () => home({ sentence: "home.offline", mcp: "waitNetwork", control: ios() ? "airplane" : "ready" })],
    ["home-wifi", "Needs Wi-Fi once", I, () => home({ sentence: "home.action", control: "wifi", mcp: "waitControl" })], ["home-pair-again", "Pairing rejected", I, () => home({ sentence: "home.action", control: "pairAgain", mcp: "waitControl" })], ["home-vpn", "Another VPN", I, () => home({ sentence: "home.action", control: "vpn", mcp: "waitControl" })], ["home-vpn-refused", "VPN refused", I, () => home({ sentence: "home.action", control: "refused", mcp: "waitControl" })], ["home-download", "Download failed", I, () => home({ sentence: "home.action", control: "download", mcp: "waitControl" })], ["home-restart", "Restart needed", I, () => home({ sentence: "home.action", control: "restart", mcp: "waitControl" })], ["home-service", "Service not found", I, () => home({ sentence: "home.action", control: "service", mcp: "waitControl" })],
    ["home-access", "Accessibility off", A, () => home({ sentence: "home.action", control: "access", mcp: "waitControl" })], ["home-battery", "Background not allowed", A, () => home({ control: "battery" })], ["home-live-ai", "An AI is using it", A, () => home({ sentence: "home.live.ai" })],
    ["home-finish", "Setup not finished", BOTH, () => home({ finish: true, empty: true })], ["home-empty", "No history yet", BOTH, () => home({ empty: true })],
  ]],
  ["Talk to AI", [["voice", "Voice", I, voice], ["assistant", "Voice (only if the assistant role works)", A, assistant], ["talk-stopbar", "Stop bar over another app", A, stopBar], ["talk-listening", "ChatGPT is listening", A, () => toast("talk.listening")], ["talk-failed", "Voice didn’t start", A, () => toast("talk.failed")], ["talk-missing", "ChatGPT not installed", A, () => toast("talk.missing")]]],
  ["Add to your AI", [["guide", "Which AI", BOTH, guides], ...Object.keys(AIS).map((ai) => [`guide-${ai}`, AIS[ai][0] || "Another AI", BOTH, () => guide(ai)])]],
  ["Test", [["test-running", "Running", BOTH, () => test("running")], ["test-passed", "Passed", BOTH, () => test("passed")], ["test-failed", "Relay not reached", BOTH, () => test("failed")], ["test-missed", "Missed the button", BOTH, () => test("missed")]]],
  ["History", [["history", "All conversations", BOTH, () => history()], ["history-swipe", "Swipe to delete", BOTH, () => history({ swiped: true })], ["history-delete", "Delete all?", BOTH, () => history({ ask: true })], ["conversation", "One conversation", BOTH, conversation], ["call", "One call", BOTH, () => call()], ["call-error", "A call that failed", BOTH, () => call("error")], ["call-gone", "Screenshot deleted", BOTH, () => call("gone")]]],
  ["Settings", [["settings", "Settings", BOTH, () => settings()], ["settings-address", "Change address?", BOTH, () => settings(true)], ["pair-again", "Pair again", I, () => pair("start", null, { again: true })], ["settings-privacy", "Where your data goes", BOTH, privacy], ["settings-licences", "Licences", BOTH, licences]]],
];
const screen = (id) => SCREENS.flatMap(([, list]) => list).find(([name]) => name === id);
const draw = (id) => screen(id)[3]();
