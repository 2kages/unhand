// Every screen of the app, as templates over copy.js. `os` is "ios" or "android", `lang` 0 English, 1 Vietnamese.
let os = "ios", lang = 0;

const HOST = "phoneconnector.kiennt.com";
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
const brand = () => `<div class="brand"><img class="wm" src="${WORDMARK[document.documentElement.dataset.mode ?? "light"]}" alt="PhoneConnector" height="${ios() ? 26 : 25}"></div>`;

// ---------- the line on Home ----------
const CONTROL = {
  ready: () => ["live", "control.ready", ios() ? "control.ready.body.ios" : "control.ready.body.android"],
  battery: () => ["live", "control.ready", "control.ready.body.android"],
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
  on: ["live", "mcp.on", "mcp.on.body"], off: ["off", "mcp.off", "mcp.off.body"], waitControl: ["off", "mcp.waitControl"],
  waitNetwork: ["busy", "mcp.waitNetwork"], connecting: ["busy", "mcp.connecting"],
};
const stateText = ([kind, title, body, button]) => `<p class="state ${kind}">${t(title)}</p>${body ? `<p class="say">${t(body)}</p>` : ""}${button ? fix(t(button[0]), button[1]) : ""}`;
const toggle = (isOn, go) => `<span class="switch ${isOn ? "on" : ""}" data-go="${go}"></span>`;
const addressCard = (copied) => `<div class="address">${ADDRESS.slice(8, 27)}…${"4f7k2m9q"}</div>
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

// ---------- onboarding ----------
const STEPS = { ios: 5, android: 5 };
const progress = (now) => `<div class="steps">${Array.from({ length: STEPS[os] }, (_, i) => `${i ? `<u class="${i < now ? "done" : ""}"></u>` : ""}<i class="${i + 1 < now ? "done" : i + 1 === now ? "now" : ""}"></i>`).join("")}</div>`;
const obBar = (step, to, later) => `<div class="bar">${to ? back(to) : `<span class="gap"></span>`}${step ? progress(step) : `<div class="mid"></div>`}${later ? `<button class="pill" data-go="${later}">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>`;
/** `step`: the number of the step, above the title. */
const intro = (title, body, step) => `<div class="intro">${step ? `<p class="step">${t("common.step", { n: step, total: STEPS[os] })}</p>` : ""}<h1 class="display">${title}</h1>${body ? `<p class="lead">${body}</p>` : ""}</div>`;
const main = (text, go, cls = "") => btn(text, { kind: `primary ${cls}`, go });
const busyMain = () => `<button class="btn primary">${`<span class="node"><i class="busy" style="border-color:color-mix(in srgb,var(--on-ink) 30%,transparent);border-top-color:var(--on-ink)"></i></span>`}</button>`;
/** Steps down the line: [state, title, body, drawing] */
const stepsCard = (steps) => card(`<div style="padding:4px 16px 12px">${steps.map(([kind, title, body, more = ""], i) => {
  const done = (k) => k === "passed";
  const strong = steps.some((step) => step[2] || step[3]);
  return part(i ? (done(steps[i - 1][0]) ? "live" : "plain") : "none", node(kind, ["next", "current"].includes(kind) ? i + 1 : undefined), i < steps.length - 1 ? (done(kind) ? "live" : "plain") : "none",
    `<div class="${strong ? "head" : ""}" style="${strong ? "" : "line-height:24px"}">${title}</div>${body ? `<p class="say">${body}</p>` : ""}${more}`);
}).join("")}</div>`);

// Realistic step times: tap and type as measured on an iPhone 14 Plus, open and scroll estimated. The AI also thinks for seconds between steps, see CALLS.
const demo = () => {
  const calls = [["did.open", { app: t("ob.demo.app") }, "2.0"], ["did.tapOn", { name: t("ob.demo.search") }, "1.8"], ["did.type", { text: t("ob.demo.typed") }, "5.8"], ["did.scroll", {}, "1.5"], ["did.tapOn", { name: t("ob.demo.filter") }, "1.8"]];
  return `<div class="demo"><p class="ask">${t("ob.does.ask1").replace(/[“”]/g, "")}</p>${calls.map(([key, values, s], i) => part("live", i === 4 ? node("live") : node("dot"), i === 4 ? "none" : "live", `<p>${t(key, values)}</p><span class="stamp">${lang ? s.replace(".", ",") : s} s</span>`)).join("")}</div>`;
};
const welcome = () => `${statusBar()}<div class="bar">${brand()}</div><div class="scroll" style="flex:1">${demo()}${intro(t("ob.welcome.title"), t("ob.welcome.body"))}</div><div class="dock" style="padding-top:4px">${main(t("ob.welcome.start"), "ob-does")}<p class="after" style="text-align:center;padding-top:8px">${t("ob.welcome.facts")}</p></div><div class="foot"></div>`;
const does = () => frame(obBar(0, "ob-welcome"), `${intro(t("ob.does.title"), t("ob.does.body"))}
  ${card(["ob.does.ask1", "ob.does.ask2", ios() ? "ob.does.ask3" : "ob.does.ask3.android"].map((k) => `<div class="row bare"><div class="quote">${t(k)}</div></div>`).join(""))}
  ${section("ob.does.control.title")}
  ${card(row("toggle_on", t("ob.does.stop"), { more: "" }) + row("lock", t("ob.does.password"), { more: "" }) + row("history", t("ob.does.history"), { more: "" }))}
  ${ios() ? "" : section("ob.needs.ai.title") + card(row("forum", `<b>${t("ob.needs.ai")}</b>`, { sub: t("ob.needs.ai.body"), more: "" }))}
  <p class="after">${t("ob.does.privacy")}</p>`, { dock: main(t("common.continue"), ios() ? "ob-needs" : "ob-access") });

const needs = ({ version = "27.2", old, noWifi } = {}) => frame(obBar(1, "ob-does"), `${intro(t("ob.needs.title"), t("ob.needs.body"), 1)}
  ${card([
    [old ? "fail" : "passed", "ob.needs.ios", t(old ? "ob.needs.ios.bad" : "ob.needs.ios.ok", { version })],
    [noWifi ? "wait" : "passed", "ob.needs.wifi", t(noWifi ? "ob.needs.wifi.bad" : "ob.needs.wifi.ok")],
    ["", "ob.needs.dev", t("ob.needs.dev.body"), "build"], ["", "ob.needs.vpn", t("ob.needs.vpn.body"), "vpn_key"], ["", "ob.needs.ai", t("ob.needs.ai.body"), "forum"],
  ].map(([kind, title, body, glyph]) => `<div class="row" style="align-items:flex-start;--cut:54px">${kind ? node(kind) : `<span class="node">${icon(glyph)}</span>`}<div><b>${t(title)}</b><p>${body}</p></div></div>`).join(""))}`,
  { dock: main(t("common.continue"), old || noWifi ? undefined : "ob-pair", old || noWifi ? "off" : "") });

/** A question of the system, drawn before it comes, with the answer marked. */
const drawnAsk = (question, no, yes) => `<div class="drawn"><div class="asks"><b>${question}</b><div><span>${no}</span><span class="yes">${yes}</span></div></div></div>`;
/** As Android asks about full control: one answer below the other, the first is the one. */
const drawnList = (question, answers) => `<div class="drawn"><div class="asks list"><b>${question}</b><div>${answers.map((text, i) => `<span class="${i ? "" : "yes"}">${text}</span>`).join("")}</div></div></div>`;
const iosAsk = (key) => drawnAsk(t(key), t("ob.ask.deny"), t("ob.ask.allow"));
const androidAsk = (key) => drawnAsk(t(key), t("a.deny"), t("a.allow"));
const entry = (name, end = "") => `<div class="entry"><span>${name}</span>${end}</div>`;
const drawn = (...entries) => `<div class="drawn">${entries.join("")}</div>`;
const settingsSearch = () => `<div class="drawn"><div class="field">${icon("search")}${page()}</div></div>`;
const settingsRow = () => `<div class="drawn"><div class="entry"><span>${page()}</span><span class="switch on"></span></div><div class="entry"><span>Pair with PhoneConnector</span>${icon("chevron_right", 18)}</div></div>`;
function pair(mode = "start", problem) {
  const waiting = mode === "waiting";
  // Before: what will happen. While it waits: only what to do in Settings.
  const steps = stepsCard(waiting ? [
    ["current", t("ob.pair.go1"), t("ob.pair.go1.body"), settingsSearch()],
    ["next", t("ob.pair.go2"), t("ob.pair.go2.body")],
    ["next", t("ob.pair.go3"), t("ob.pair.go3.body"), settingsRow()],
  ] : [["current", t("ob.pair.s1"), t("ob.pair.s1.body"), iosAsk("ob.pair.ask")], ["next", t("ob.pair.s2"), t("ob.pair.s2.body")], ["next", t("ob.pair.s3")]]);
  const top = problem === "back" ? note("live", "history", t("ob.pair.back.title"), t("ob.pair.back.body"))
    : problem ? note("fail", "error", "", t(`why.${problem}`), problem === "local-network" ? fix(t("common.openSettings")) : "") : "";
  const bottom = waiting ? note("", "help", t("ob.pair.missing.title"), t("ob.pair.missing.body"))
    : problem === "back" ? "" : note("", "info", t("ob.pair.restart.title"), t("ob.pair.restart.body"));
  const dock = mode === "prompt" ? busyMain()
    : waiting ? `<div class="part" style="padding:0 4px 10px;align-items:center;gap:10px">${node("busy")}<p style="padding:0;font:var(--type-detail);color:var(--ink2);letter-spacing:0">${t("ob.pair.waiting")}</p></div>${main(t("ob.pair.go"), "ob-vpn-paired")}${btn(t("common.cancel"), { kind: "plain", go: "ob-pair-stopped" })}`
    : main(t("ob.pair.start"), "ob-pair-prompt");
  return frame(obBar(2, waiting ? undefined : "ob-needs"), `${waiting ? intro(t("ob.pair.go.title"), t("ob.pair.go.body"), 2) : intro(t("ob.pair.title"), t("ob.pair.body"), 2)}${top}${steps}${bottom}`, { dock, over: mode === "prompt" ? alertBox(say("Allow “PhoneConnector” to find devices on local networks?", "Cho phép “PhoneConnector” tìm các thiết bị trên mạng cục bộ?"), t("sys.localNetwork"), [[say("Don’t Allow", "Từ chối"), "", "ob-pair-local"], [say("Allow", "Cho phép"), "main", "ob-pair-waiting"]], { system: true }) : "" });
}
/** `paired`: just come from Settings. */
const vpn = (problem, prompt, paired) => frame(obBar(3, "ob-pair"), `${intro(t("ob.vpn.title"), t("ob.vpn.body"), 3)}
  ${problem ? note("fail", "error", "", t(problem)) : paired ? note("live", "check", t("ob.pair.done.title"), t("ob.pair.done.body")) : ""}
  ${iosAsk("ob.vpn.ask").replace('"drawn"', '"drawn alone"')}
  ${card(["ob.vpn.why1", "ob.vpn.why2", "ob.vpn.why3"].map((k, i) => row(["sync", "apps", "toggle_on"][i], t(k), { more: "" })).join(""))}`,
  { dock: prompt ? busyMain() : main(t(problem ? "common.retry" : "ob.vpn.go"), "ob-vpn-prompt"), over: prompt ? alertBox(say("“PhoneConnector” Would Like to Add VPN Configurations", "“PhoneConnector” muốn thêm cấu hình VPN"), say("All network activity on this iPhone may be filtered or monitored when using VPN.", "Mọi hoạt động mạng trên iPhone này có thể bị lọc hoặc theo dõi khi dùng VPN."), [[say("Don’t Allow", "Từ chối"), "", "ob-vpn-refused"], [say("Allow", "Cho phép"), "main", "ob-start"]], { system: true }) : "" });

/** The first start: three legs. `at`: which one is going on or broken. */
function start(at, kind = "busy", why, button = "common.retry", go = "ob-start") {
  const names = ["ob.start.vpn", "ob.start.image", "ob.start.phone"];
  const legs = names.map((k, i) => [i < at ? "passed" : i === at ? kind : "next", t(k), i === at && why ? t(why) : k === "ob.start.image" ? t("ob.start.image.body") : "", i === at && why && button ? fix(t(button), go) : ""]);
  const ready = at === 3;
  return frame(obBar(3), `${intro(t(ready ? "ob.start.ready" : "ob.start.title"), ready || why ? "" : t("ob.start.wait"), 3)}${stepsCard(legs)}`, { dock: ready ? main(t("common.continue"), "ob-test") : "" });
}

// Known by name only: their logos are not ours to show. [name, steps, page, where to talk to it, what to try if nothing happens]
const AIS = {
  chatgpt: ["ChatGPT", 3, "chatgpt.com/plugins", "at"], claude: ["Claude", 2, "claude.ai", "plus"],
  claudecode: ["Claude Code", 0, `claude mcp add --transport http --scope user phone ${ADDRESS}…4f7k2m9q`, "command"], codex: ["Codex", 0, `codex mcp add phone --url ${ADDRESS}…4f7k2m9q`, "command"],
  gemini: ["Gemini", 3, "gemini.google.com", "at"], other: ["", 2, "", "other"],
};
/** The list of AIs. Whatever is true of one stands right below its name. */
const aiList = (prefix) => card(Object.entries(AIS).map(([k, [name]]) => row("", `<b>${name || t("ai.other")}</b>`, { sub: t(k === "other" ? "ai.other.body" : `ai.${k}`), go: `${prefix}-${k}` })).join(""));
/** What to look for on the page of the AI: names only as those pages show them. Gemini's we haven't seen. */
const PAGES = {
  chatgpt: [drawn(entry("Add custom MCP server", icon("chevron_right", 18))), drawn(entry("Server URL", `<span class="dimmed">${HOST}…</span>`), entry("Authentication", `<span class="dimmed">No authentication</span>`)), drawn(entry("I understand", icon("check", 18)), entry("Create as a plugin"))],
  claude: [drawn(entry("Add custom connector", icon("chevron_right", 18))), drawn(entry("Sign-in method", `<span class="dimmed">No sign-in</span>`))],
};
/** The steps for one AI, each with its own button where there is something to press. */
function aiSteps(ai) {
  const [name, count, site] = AIS[ai];
  if (!count) return `${stepsCard([
      ["next", t("guide.command"), "", `<div class="address" style="white-space:normal;overflow-wrap:anywhere;margin-top:8px">${site}</div><div class="copyrow">${btn(t("guide.command.copy"), { small: true, glyph: "content_copy" })}<button class="circle">${icon("share", 19)}</button></div><p class="warn">${t("guide.command.warn")}</p>`],
      ["next", t("guide.command.run"), t("guide.command.run.body")],
    ])}${note("", "info", "", t(`guide.${ai}.note`))}`;
  const address = `<div class="address" style="margin-top:8px">${ADDRESS.slice(8, 27)}…4f7k2m9q</div>
    <div class="copyrow">${btn(site ? t("guide.go", { ai: name }) : t("home.address.copy"), { small: true, glyph: site ? "arrow_outward" : "content_copy" })}<button class="circle">${icon("share", 19)}</button></div><p class="warn">${t("home.address.warn")}</p>`;
  return `${stepsCard([
      ["next", t("guide.address"), site ? t("ob.connect.computer", { site }) : "", address],
      ...Array.from({ length: count }, (_, i) => ["next", `<span class="sentence">${t(`guide.${ai}.${i + 1}`)}</span>`, "", PAGES[ai]?.[i] ?? ""]),
    ])}${note("wait", "info", "", t(`guide.${ai}.note`))}`;
}
const addTitle = (ai) => (ai === "other" ? t("guide.title") : t("guide.add", { ai: AIS[ai][0] }));
const choose = () => frame(obBar(4, "ob-test-passed", "home-finish"), `${intro(t("ob.connect.title"), t("ob.connect.body"), 4)}${aiList("ob-connect")}`);
const connect = (ai) => frame(obBar(4, "ob-connect", "home-finish"), `${intro(addTitle(ai), "", 4)}${aiSteps(ai)}`, { dock: main(t("ob.connect.added"), `ob-try-${ai}`) });
const guides = () => frame(bar(t("guide.title")), aiList("guide"));
const guide = (ai) => frame(bar(addTitle(ai), { to: "guide" }), aiSteps(ai));

/** The first request: the page waits until an AI has really called. */
function firstRequest(ai, passed) {
  const [name, count, , help] = AIS[ai], values = { ai: name || t("ai.other") }, chat = count && ai !== "other";
  if (passed) return frame(obBar(5), `<div style="padding:28px 0 4px"><div style="zoom:2.4;width:24px">${node("live")}</div></div>${intro(t("ob.try.done"), t("ob.try.done.body", values), 5)}
    ${card(`<div style="padding:4px 16px 8px">${[["did.open", { app: say("Maps", "Bản đồ") }, "2.0"], ["did.tapOn", { name: say("Search", "Tìm kiếm") }, "1.8"], ["did.type", { text: say("café", "cà phê") }, "5.8"]].map(([k, v, s], i) => part(i ? "live" : "none", node("dot"), i < 2 ? "live" : "none", `<div class="kv" style="line-height:24px"><span>${t(k, v)}</span><span class="stamp" style="line-height:24px">${lang ? s.replace(".", ",") : s} s</span></div>`)).join("")}</div>`)}
    ${card((ios() ? [["apps", "ob.done.keep.ios"], ["toggle_on", "ob.done.stop"], ["sync", "ob.done.restart.ios"]] : [["apps", "ob.done.keep.android"], ["toggle_on", "ob.done.stop"]]).map(([glyph, k]) => row(glyph, `<span class="small">${t(k)}</span>`, { more: "" })).join("") + (ios() && ai === "chatgpt" ? row("record_voice_over", t("home.talk.setup"), { go: "voice" }) : ""))}`,
    { dock: main(t("ob.done.home"), "home-ready") });
  return frame(obBar(5, `ob-connect-${ai}`, "home-finish"), `${intro(t(ai === "other" ? "ob.try.title.other" : "ob.try.title", values), t(help === "command" ? "ob.try.body.computer" : "ob.try.body", values), 5)}
    ${card(`<div class="pad"><p class="quote">${t("ob.try.prompt")}</p></div>`)}
    <div class="waiting">${node("busy")}<p>${t("ob.try.waiting")}</p></div>
    ${section("ob.try.help")}
    ${card([`ob.try.help.${help}`, ios() ? "ob.try.help.ios" : "ob.try.help.android", "ob.try.help.again"].map((k, i) => row([help === "command" ? "code" : "forum", "lock", "sync"][i], `<span class="small">${t(k, values)}</span>`, { more: "" })).join(""))}`,
    { dock: main(t(chat ? "ob.try.go" : "ob.try.copy", values), "ob-try-chatgpt-done") });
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
const obTest = (mode) => frame(obBar(3, ios() ? undefined : "ob-battery", "home-finish"), `${intro(t(mode === "running" ? "ob.test.title" : TITLES[mode]), "", 3)}${testBody(mode)}`, { dock: mode === "passed" ? main(t("common.continue"), "ob-connect") : mode === "running" ? busyMain() : main(t("common.retry"), "ob-test") });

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
/** `blocked`: the owner came back, and it is still off. */
const access = (on, blocked, first) => frame(obBar(1, "ob-does"), `${intro(t(on ? "a.access.on" : "a.access.title"), t("a.access.body"), 1)}
  ${blocked ? note("wait", "info", t("a.restricted.title"), t("a.restricted.body"), drawn(entry("⋮", `<span>${t("a.restricted.drawn")}</span>`)) + fix(t("a.restricted.go"))) : first ? note("wait", "info", "", t("a.restricted.first")) : ""}
  ${stepsCard([[on ? "passed" : "current", t("a.access.s1")], [on ? "passed" : "next", t("a.access.s2"), t("a.access.s2.body")], [on ? "passed" : "next", t("a.access.s3"), "", `<div class="drawn"><div class="entry"><span>${t("a.access.drawn")}</span><span class="switch on"></span></div></div>${drawnList(t("a.access.dialog"), [t("a.allow"), t("a.deny"), t("a.uninstall")])}`]])}${on ? "" : `<p class="after">${t("a.access.back")}</p>`}`, { dock: on ? main(t("common.continue"), "ob-battery") : main(t("a.access.go"), "ob-access-on") });
const battery = (on, prompt) => frame(obBar(2, "ob-access"), `${intro(t(on ? "a.battery.on" : "a.battery.title"), t("a.battery.body"), 2)}${on ? note("live", "check", "", t("settings.allowed")) : `<p class="lead">${t("a.battery.next")}</p>${androidAsk("a.battery.dialog").replace('"drawn"', '"drawn alone"')}`}${note("", "info", "", t("a.battery.maker"))}`,
  { dock: on ? main(t("common.continue"), "ob-test") : main(t("a.battery.go"), "ob-battery-prompt") + btn(t("a.battery.skip"), { kind: "plain", go: "ob-test" }),
    over: prompt ? alertBox(say("Let app always run in background?", "Cho phép ứng dụng luôn chạy trong nền?"), say("Allowing PhoneConnector to always run in the background may reduce battery life.", "Việc cho phép PhoneConnector luôn chạy trong nền có thể làm giảm thời lượng pin."), [[say("Deny", "Từ chối"), "", "ob-battery"], [say("Allow", "Cho phép"), "", "ob-battery-on"]]) : "" });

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
    ["ob-welcome", "Welcome", BOTH, welcome], ["ob-does", "What it does", BOTH, does],
    ["ob-needs", "1 Check", I, () => needs()], ["ob-needs-wifi", "1 Check: no Wi-Fi", I, () => needs({ noWifi: true })], ["ob-needs-old", "1 Check: iOS too old", I, () => needs({ old: true, version: "26.4" })],
    ["ob-pair", "2 Pair", I, () => pair()], ["ob-pair-prompt", "2 Pair: Local Network", I, () => pair("prompt")], ["ob-pair-waiting", "2 Pair: waiting", I, () => pair("waiting")],
    ["ob-pair-back", "2 Pair: after the restart", I, () => pair("start", "back")], ["ob-pair-wifi", "2 Pair: no Wi-Fi", I, () => pair("start", "no-wifi")], ["ob-pair-local", "2 Pair: Local Network refused", I, () => pair("start", "local-network")], ["ob-pair-stopped", "2 Pair: stopped or timed out", I, () => pair("start", "stopped")], ["ob-vpn-paired", "2 Paired, on to 3", I, () => vpn(null, false, true)],
    ["ob-vpn", "3 Allow the VPN", I, () => vpn()], ["ob-vpn-prompt", "3 VPN: iOS asks", I, () => vpn(null, true)], ["ob-vpn-refused", "3 VPN: refused", I, () => vpn("why.vpn-refused")], ["ob-vpn-other", "3 VPN: another one is on", I, () => vpn("why.vpn")],
    ["ob-start", "3 First download", I, () => start(1)], ["ob-start-download", "3 Download failed", I, () => start(1, "fail", "why.download")], ["ob-start-restart", "3 Restart needed", I, () => start(1, "fail", "why.restart-needed")], ["ob-start-service", "3 Service not found", I, () => start(2, "fail", "why.pairing-service-not-found")], ["ob-start-wifi", "3 On mobile data", I, () => start(2, "wait", "why.mobile-data", null)], ["ob-start-pair", "3 Pairing rejected", I, () => start(2, "wait", "why.pairing-rejected", "settings.pairAgain", "ob-pair")], ["ob-start-ready", "3 Ready (only when you go back)", I, () => start(3)],
    ["ob-access", "1 Accessibility", A, () => access()], ["ob-access-blocked", "1 Accessibility: came back, still off", A, () => access(false, true)], ["ob-access-first", "1 Accessibility: known to be restricted", A, () => access(false, false, true)], ["ob-access-on", "1 Accessibility: on", A, () => access(true)], ["ob-battery", "2 Background", A, () => battery()], ["ob-battery-prompt", "2 Background: Android asks", A, () => battery(false, true)], ["ob-battery-on", "2 Background: allowed", A, () => battery(true)],
    ["ob-test", "3 Test: running", BOTH, () => obTest("running")], ["ob-test-passed", "3 Test: passed", BOTH, () => obTest("passed")], ["ob-test-failed", "3 Test: failed", BOTH, () => obTest("failed")],
    ["ob-connect", "4 Which AI", BOTH, choose], ...Object.keys(AIS).map((ai) => [`ob-connect-${ai}`, `4 Add it: ${AIS[ai][0] || "another AI"}`, BOTH, () => connect(ai)]),
    ...Object.keys(AIS).map((ai) => [`ob-try-${ai}`, `5 First request: ${AIS[ai][0] || "another AI"}`, BOTH, () => firstRequest(ai)]), ["ob-try-chatgpt-done", "5 It works", BOTH, () => firstRequest("chatgpt", true)],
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
  ["Settings", [["settings", "Settings", BOTH, () => settings()], ["settings-address", "Change address?", BOTH, () => settings(true)], ["pair-again", "Pair again", I, () => pair().replace(/<div class="steps">.*?<\/div>/, `<div class="mid">${t("settings.pairAgain")}</div>`).replace('data-go="ob-needs"', 'data-go="settings"')], ["settings-privacy", "Where your data goes", BOTH, privacy], ["settings-licences", "Licences", BOTH, licences]]],
];
const screen = (id) => SCREENS.flatMap(([, list]) => list).find(([name]) => name === id);
const draw = (id) => screen(id)[3]();
