// The first start (setup, five steps) and the moment an AI connects (it asks, the owner answers on the phone). iPhone.
// Made of the parts in screens.js. One page: a picture, a title, one button.

// ---------- the page of a setup step ----------
const WORDMARK = () => `../../brand/wordmark-${document.documentElement.dataset.theme === "dark" ? "dark" : "light"}.svg`;
const brand = () => `<div class="brand"><img src="${WORDMARK()}" alt="Unhand" height="26"></div>`;
const obBar = (step, to, later) => `<div class="bar">${to ? backBtn(to) : `<span class="gap"></span>`}${step ? stepsBar(step) : `<div class="mid"></div>`}${later ? `<button class="pill" data-go="${later}">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>`;
const intro = (title, body) => `<div class="intro"><h1 class="display">${title}</h1>${body ? `<p class="lead">${body}</p>` : ""}</div>`;
const busyMain = () => `<button class="btn primary">${node("busy onink")}</button>`;
const trouble = (kind, glyph, text, title = "") => `<div class="note ${kind}">${icon(glyph, 18)}<div>${title ? `<b>${title}</b>` : ""}${text}</div></div>`;
/** The picture takes the room that is left, so the words and the button stand at the bottom, where the thumb is. */
const ob = ({ step, back, later, bar: own, art = "", title, body, extra = "", dock = "", over = "" }) =>
  flow(own ?? obBar(step, back, later), `${art}${intro(title, body)}${extra}`, dock, { over });
/** Where iOS is about to ask, and no real picture of its question exists: a plain sign of our own, nothing of iOS is drawn. */
const emblem = (glyph) => `<div class="ob-art fill emblem"><span>${icon(glyph, 60)}</span></div>`;
const inSettings = (help) => waiting(t("ob.pair.waiting")) + closed(t("ob.pair.missing.title"), `<p>${t("ob.pair.missing.body")}</p>`, help);
/** Something is in the way of a step: what it is as the title, what to do as the sentence. The page of the step itself comes back when it is gone. */
const noWifi = (step, back) => ob({ step, back, art: bigMark("wait", "wifi"), title: t("ob.wifi.title"), body: t("ob.wifi.body"), extra: waiting(t("ob.wifi.wait")) });
const refused = (step, back, again) => ob({ step, back, art: bigMark("fail", "wifi"), title: t("ob.local.title"), body: t("why.local-network"), dock: main(t("common.openSettings")) + quiet(t("common.retry"), again) });
const BACK = ["ios", "", "shot.back"]; // nothing brings the owner back to the app, so the list says it
const SEARCH = ["ios", "settings-search-paste", "shot.search.ios", { en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6] }, 29];

// ---------- welcome ----------
// Step times: tap and type as measured on an iPhone 14 Plus, open and scroll estimated. An illustration, not a recording.
const DEMO = () => [["did.open", { app: t("ob.demo.app") }, "2.0"], ["did.tapOn.ios", { name: t("ob.demo.search") }, "1.8"], ["did.type", { text: t("ob.demo.typed") }, "5.8"], ["did.scroll", {}, "1.5"], ["did.tapOn.ios", { name: t("ob.demo.filter") }, "1.8"]];
const seconds = (s) => `${lang ? s.replace(".", ",") : s} s`;
const demo = () => `<div class="drawn ob-art fill n1"><div class="demo"><p class="ask">${t("ob.demo.ask")}</p>${DEMO().map(([key, values, s], i, all) => part("live", i === all.length - 1 ? node("live") : node("dot"), i === all.length - 1 ? "none" : "live", `<p>${t(key, values)}</p><span class="stamp">${seconds(s)}</span>`)).join("")}</div></div>`;
/** `old`: an iPhone below iOS 27, the only thing checked before the owner starts. `langs`: the language, before anything else is read. `which`: which AIs. */
function welcome({ old, langs, which } = {}) {
  const pill = `<button class="pill lang" data-go="ob-welcome-lang">${icon("language", 18)}${t("settings.language.value")}</button>`;
  const over = langs ? languageSheet("ob-welcome")
    : which ? sheet(`<h2>${t("which.title")}</h2>${card(Object.values(AIS).map(([name, , tag]) => `<div class="row bare"><div><b>${name || t("ai.other")}</b></div><span class="value">${t(tag)}</span></div>`).join(""))}<p class="lead small">${t("which.chatgpt")}</p>${btn(t("which.check"))}`, "ob-welcome") : "";
  return ob({ bar: `<div class="bar">${brand()}${pill}</div>`, art: demo(),
    title: t(old ? "ob.old.title" : "ob.welcome.title"), body: t(old ? "ob.old.body" : "ob.welcome.body.ios"),
    dock: old ? main(t("common.openSettings")) : main(t("ob.welcome.start.ios"), "ob-local") + quiet(t("ob.welcome.which.ios"), "ob-which"), over });
}

// ---------- step 1: the local network, then Developer Mode ----------
/** iOS shows Developer Mode only once an app has offered to pair, and the offer brings iOS's question about the local network. So that question comes first. */
function local({ problem, prompt } = {}) {
  if (problem === "no-wifi") return noWifi(1, "ob-welcome");
  if (problem) return refused(1, "ob-welcome", "ob-local-prompt");
  return ob({ step: 1, back: "ob-welcome", art: emblem("wifi"),
    title: t("ob.local.title"), body: t("ob.local.body"),
    dock: prompt ? busyMain() : main(t("common.continue"), "ob-local-prompt"),
    over: prompt ? alertBox(t("ob.pair.ask"), t("sys.localNetwork"), [[t("ob.ask.deny"), "", "ob-local-refused"], [t("ob.ask.allow"), "", "ob-dev"]], { system: true }) : "" });
}
/** Left out when the app can read that the switch is on. After the restart the app opens on step 2. */
function devMode({ waits, help, why } = {}) {
  return ob({ step: 1, back: "ob-local",
    art: shots(SEARCH, ["ios", "rebuilt-restart-sheet", "shot.dev.restart", { en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7] }, 36.3], ["ios", "rebuilt-turn-on-alert", "shot.dev.turnOn", { en: [50.5, 57.5, 87, 63.1], vi: [50.5, 59.6, 87, 65.5] }, 34.5], BACK),
    title: t("ob.dev.title"), body: waits ? "" : t("ob.dev.body"), extra: waits ? inSettings(help) : closed(t("ob.dev.why.title"), `<p>${t("ob.dev.why.body")}</p>`, why),
    dock: main(t("ob.dev.go"), waits ? "ob-pair" : "ob-dev-waiting") + quiet(t("ob.dev.already.ios"), "ob-pair") });
}

// ---------- step 2: pair ----------
/** `on`: paired, and the owner went back. `again`: from Settings or from "Needs pairing again", where it is one page and not a step. */
function pair({ waits, on, problem, again, help } = {}) {
  if (problem === "no-wifi") return noWifi(2, "ob-dev");
  if (problem === "local-network") return refused(2, "ob-dev", "ob-pair");
  return ob({ step: 2, back: again ? "set" : "ob-dev", bar: again ? bar("", { to: "set" }) : undefined,
    art: on ? bigMark() : shots(SEARCH, ["ios", "rebuilt-developer-mode-on", "shot.pair.row.ios", { en: [5, 39.3, 95, 45.2], vi: [5, 41.4, 95, 47.4] }, 15.5], BACK),
    title: t(on ? "ob.pair.on" : again ? "settings.pairAgain" : "ob.pair.title"), body: waits || on ? "" : t(again ? "ob.pair.where" : "ob.pair.body"), extra: problem ? trouble("fail", "error", t(`why.${problem}`)) : waits ? inSettings(help) : "",
    dock: on ? main(t("common.continue"), "ob-vpn") : main(t("common.openSettings"), waits ? (again ? "set" : "ob-vpn") : again ? "set-pair-waiting" : "ob-pair-waiting") });
}

// ---------- step 3: the VPN, then getting ready ----------
const vpn = ({ problem, prompt, other } = {}) => ob({ step: 3, back: "ob-pair", art: problem ? bigMark("fail", "vpn_key") : emblem("vpn_key"),
  title: t(problem === "why.vpn" ? "fail.vpn" : "ob.vpn.title"), body: t(problem ?? "ob.vpn.body"), extra: problem ? "" : closed(t("ob.vpn.other.title"), `<p>${t("ob.vpn.other.body")}</p>`, other),
  dock: prompt ? busyMain() : main(t(problem ? "common.retry" : "ob.vpn.go"), "ob-vpn-prompt"),
  over: prompt ? alertBox(t("ob.vpn.ask"), t("ob.vpn.ask.body"), [[t("ob.ask.deny"), "", "ob-vpn-refused"], [t("ob.ask.allow"), "", "ob-start"]], { system: true }) : "" });
/** The first start and the check on one page, with nothing to tap. `at`: the leg going on or broken; past the last one it is ready.
    The button is a real one, which VoiceOver can see: the check finds it by reading the screen. */
const READY = ["ob.start.vpn", "ob.start.phone", "ob.start.image", "ob.start.test.ios"];
function ready({ at = 3, kind = "busy", title = "control.unreachable", why, button = "common.retry", go = "ob-start" } = {}) {
  const done = at >= READY.length, broken = !done && kind !== "busy";
  if (broken) return ob({ step: 3, later: "ctl-finish", art: bigMark(kind, { "control.wifi": "wifi", "control.pairAgain": "phonelink_setup", "fail.restart": "restart" }[title]), title: t(title), body: t(why),
    extra: title === "control.wifi" ? waiting(t("ob.wifi.wait")) : "", dock: button ? main(t(button), go) : "" });
  if (title === "control.airplane.ios") return ob({ step: 3, later: "ctl-finish", art: bigMark(), title: t(title), body: t("control.airplane.body"), extra: waiting(t("mcp.waitNetwork")) });
  return ob({ step: 3, later: "ctl-finish",
    art: `<div class="drawn ob-art fill"><div class="target ${done ? "hit" : ""}"><span class="big"></span>${t(done ? "test.pressed" : "test.target")}</div></div>`,
    title: t(done ? "ob.start.ready.ios" : "ob.start.title"), body: done ? t("ob.start.ready.body") : "",
    extra: done ? "" : waiting(t(READY[at])), dock: done ? main(t("common.continue"), "ob-add") : "" });
}

// ---------- step 5: the first request, and the end ----------
/** The page waits until the AI has really called, and then it is the end. */
function firstRequest({ passed, help } = {}) {
  if (passed) return ob({ step: 6,
    art: `<div class="drawn ob-art fill"><div class="won">${node("passed")}<span>ChatGPT</span></div><div class="calls">${DEMO().slice(0, 3).map(([k, v, s], i) => part(i ? "live" : "none", node("dot"), i < 2 ? "live" : "none", `<div class="kv"><span>${t(k, v)}</span><span class="stamp">${seconds(s)}</span></div>`)).join("")}</div></div>`,
    title: t("ob.try.done"), body: t("ob.done.keep.ios"), dock: main(t("ob.done.home"), "ctl-ready") });
  return ob({ step: 5, back: "ob-add-done", later: "ctl-ready",
    art: `<div class="drawn ob-art fill"><p class="ask">${t("ob.try.prompt")}</p>${waiting(t("ob.try.waiting"))}</div>`,
    title: t("ob.try.title"), body: t("ob.try.body"), extra: closed(t("ob.try.help"), `<p>${t("ob.try.help.at")} ${t("ob.try.help.unlocked")}</p>`, help),
    dock: main(t("ob.try.go"), "ob-try-done") });
}

// ---------- the moment an AI connects ----------
/** The line, cut: the AI on one side, this iPhone on the other, and nothing between them until the owner answers. */
const bridge = () => `<div class="ob-art fill bridge"><span>${icon("forum", 30)}</span><i></i><span>${icon("smartphone", 30)}</span></div>`;
// The AI's sign-in page (the relay's) shows one number and sends the owner here. The phone shows that number among two others:
// who taps the right one has that page before them, and not a request that somebody else started with the same address.
// [name, where the access goes, whether the relay knows that name for that host]
const ASKERS = { chatgpt: ["ChatGPT", "chatgpt.com", true], claudecode: ["Claude Code", "localhost", false], unknown: ["PhoneHelper", "phonehelper.app", false] };
/**
 * Over everything, whatever the owner is doing: the AI's page waits two minutes. One thing to do: tap the number, or say no.
 * `result`: "wrong" another number was tapped, "late" nobody answered in time. `from`: the page below, to which the answer leads.
 */
function asking(who = "chatgpt", { result, from = "add" } = {}) {
  const [name, host, sure] = ASKERS[who], values = { ai: name, host };
  const below = { add: ["add-done", "add-waiting"], setup: ["ob-add-done", "ob-add-waiting"], control: ["ctl-connected", "ctl-ready"] }[from], [yes, no] = below;
  const self = from === "add" ? (who === "chatgpt" ? "ask" : `ask-${who}`) : `${from === "setup" ? "ob" : "ctl"}-ask`;
  if (result) return flow("", `${bigMark("fail")}${intro(t(result === "wrong" ? "ask.wrong" : "ask.late", values), t(result === "wrong" ? "ask.wrong.body" : "ask.late.body", values))}`, main(t("ask.ok"), no));
  const source = host === "localhost" ? t("signin.ask.local", values) : t(sure ? "signin.ask.sure" : "signin.ask.unsure", values);
  return flow("", `${bridge()}<div class="asking">${intro(t("signin.ask.title", values), t("ask.body"))}
      <div class="numbers">${["31", "47", "76"].map((n) => `<button data-go="${n === "47" ? yes : `${self}-wrong`}">${n}</button>`).join("")}</div>
      ${trouble(sure ? "" : "wait", sure ? "info" : "error", source)}</div>`,
    `<p class="beware">${t("ask.notYou")}</p>${btn(t("signin.ask.deny"), { go: no })}`);
}
/** It is in: the same page whether the Add page was open or not. */
const connected = (who, go) => flow("", `${bigMark()}${intro(t("add.done", { ai: ASKERS[who][0] }), t("add.done.body"))}`, main(t("common.done"), go));
