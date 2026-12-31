// The first start (setup, five steps) and the moment an AI connects (it asks, the owner answers on the phone). iPhone.
// One page: one picture, a short title, at most one sentence, one button; 20 words at most. Everything else is behind "?",
// and what iPhone itself leads through is not told. Made of the parts in screens.js.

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
/** Something is in the way of a step: what it is as the title, what to do as the sentence. The page of the step itself comes back when it is gone. */
const noWifi = (step, back) => ob({ step, back, art: bigMark("wait", "wifi"), title: t("ob.wifi.title"), extra: waiting(t("ob.wifi.wait")) });
const refused = (step, back, again) => ob({ step, back, art: bigMark("fail", "wifi"), title: t("ob.local.title"), body: t("why.local-network"), dock: main(t("common.openSettings")) + quiet(t("common.retry"), again) });

// In Settings one picture holds one thing to tap, cut close around it: no keyboard, none of Apple's small print.
const NEAR = 24, PASTE = ["ios", "settings-search-paste", "", { en: [8, 48.8, 21.5, 52.8], vi: [8, 48.6, 18, 52.6] }, 42.6];
const SWITCH = ["ios", "rebuilt-developer-mode-off", "", { en: [73.5, 18.6, 90.2, 22.3] }, 0.4];
const RESTART = ["ios", "rebuilt-restart-sheet", "", { en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7] }, { en: 39.4, vi: 39.7 }];
const ROW = ["ios", "rebuilt-developer-mode-on", "", { en: [5, 39.3, 95, 45.2], vi: [5, 41.4, 95, 47.4] }, { en: 34.6, vi: 36.8 }];

// ---------- welcome ----------
/** What the app does, in one picture: a wish, and the phone that is being tapped. No words of an app in it. */
const wish = () => `<div class="drawn ob-art fill wish"><p class="ask">${t("ob.demo.ask.ios")}</p><div class="hand"><div class="snap"><i class="road" style="top:300px"></i><i class="road" style="top:470px;rotate:32deg"></i><i class="road" style="top:150px;rotate:74deg;left:120px"></i><i class="pin" style="top:250px;left:90px"></i><i class="pin" style="top:120px;left:290px"></i><i class="touch"></i></div></div></div>`;
/** `old`: an iPhone below iOS 27, the only thing checked before the owner starts. `waits`: iPhone asks over this page, and the button waits: iOS doesn't say when it asks. */
const welcome = ({ over = "", old, langs, waits } = {}) => ob({ bar: `<div class="bar">${brand()}<button class="pill lang" data-go="ob-welcome-lang">${icon("language", 18)}${t("settings.language.value")}</button></div>`, art: old ? bigMark("wait", "restart") : wish(),
  title: old ? t("ob.old.title") : t("ob.welcome.title.ios"), body: old ? t("ob.old.body") : "",
  dock: old ? main(t("common.openSettings")) : (waits ? busyMain() : main(t("ob.welcome.start.ios"), "ob-local-prompt")) + quiet(t("ob.welcome.which.ios"), "ob-which"), over: langs ? languageSheet("ob-welcome") : over });
const whichAIs = () => welcome({ over: sheet(`<h2>${t("which.title")}</h2>${card([...Object.values(AIS).map(([name]) => name).filter(Boolean), t("which.other")].map((name) => `<div class="row bare"><div><b>${name}</b></div></div>`).join(""))}<p class="lead small">${t("which.chatgpt")}</p>${btn(t("which.check"))}`, "ob-welcome") });

// ---------- step 1: the local network, then Developer Mode ----------
/** iOS shows Developer Mode only once an app has offered to pair, and the offer brings iOS's question about the local network. So it comes right after Start, over Welcome, with our reason in it. Only a "no" gets a page. */
const local = (problem) => problem === "no-wifi" ? noWifi(1, "ob-welcome") : problem ? refused(1, "ob-welcome", "ob-local-prompt")
  : welcome({ waits: true, over: alertBox(t("ob.pair.ask"), t("sys.localNetwork"), [[t("ob.ask.deny"), "", "ob-local-refused"], [t("ob.ask.allow"), "", "ob-dev"]], { system: true }) });
/** Left out when the app can read that the switch is on. Back from Settings without a restart it is the same page. After the restart the app opens on step 2. */
const devMode = ({ help } = {}) => ob({ step: 1, back: "ob-welcome", art: photo(NEAR, PASTE, SWITCH, RESTART), title: t("ob.dev.title"),
  extra: said(t("ob.dev.step.paste"), t("ob.dev.step.switch"), t("ob.dev.step.restart")),
  dock: act(main(t("ob.dev.go"), "ob-pair"), "ob-dev-waiting-help"),
  over: help ? helpSheet("ob-dev", [[t("ob.pair.missing.title"), t("ob.pair.missing.body")], [t("ob.dev.why.title"), t("ob.dev.why.body")]], btn(t("ob.dev.already.ios"), { go: "ob-pair" })) : "" });

// ---------- step 2: pair ----------
/** `on`: paired, and the owner went back. `again`: from Settings or from "Needs pairing again", where it is one page and not a step. */
const pair = ({ help, problem, again, on } = {}) => problem === "no-wifi" ? noWifi(2, "ob-dev") : problem === "local-network" ? refused(2, "ob-dev", "ob-pair")
  : on ? ob({ step: 2, back: "ob-dev", art: bigMark(), title: t("ob.pair.on"), dock: main(t("common.continue"), "ob-vpn") })
  : ob({ step: 2, back: "ob-dev", bar: again ? bar("", { to: "set" }) : undefined, art: photo(NEAR, PASTE, ROW), title: t(again ? "settings.pairAgain" : "ob.pair.title"),
  body: problem ? t("why.stopped") : "", extra: problem ? "" : said(t("ob.pair.step.paste"), t("ob.pair.step.row")),
  dock: act(main(t("common.openSettings"), again ? "set" : "ob-vpn"), again ? undefined : "ob-pair-waiting-help"),
  over: help ? helpSheet("ob-pair", [[t("ob.pair.missing.title"), t("ob.pair.missing.body")]]) : "" });

// ---------- step 3: the VPN, then getting ready ----------
const vpn = ({ help, prompt, problem } = {}) => problem ? ob({ step: 3, back: "ob-pair", art: bigMark("fail", "vpn_key"),
    title: t({ "why.vpn": "fail.vpn", "why.vpn-refused": "fail.vpnRefused" }[problem]), body: t(problem), dock: main(t("common.retry"), "ob-vpn-prompt") })
  : ob({ step: 3, back: "ob-pair", art: emblem("vpn_key"), title: t("ob.vpn.title"), body: t("ob.vpn.body"),
  dock: act(main(t("ob.vpn.go"), "ob-vpn-prompt"), "ob-vpn-help"),
  over: prompt ? alertBox(t("ob.vpn.ask"), t("ob.vpn.ask.body"), [[t("ob.ask.deny"), "", "ob-vpn-refused"], [t("ob.ask.allow"), "", "ob-start"]], { system: true }) : help ? helpSheet("ob-vpn", [[t("ob.vpn.other.title"), t("ob.vpn.other.body")], [t("ob.vpn.warns.title"), t("ob.vpn.warns.body")]]) : "" });
/** The first start and the check on one page, with nothing to tap. `at`: the leg going on or broken; past the last one it is ready, says so, and goes on by itself.
    The button is a real one, which VoiceOver can see: the check finds it by reading the screen. */
const READY = ["ob.start.vpn", "ob.start.phone", "ob.start.image", "ob.start.test.ios"];
function ready({ at = 3, kind = "busy", title = "control.unreachable", why, button = "common.retry", go = "ob-start" } = {}) {
  const done = at >= READY.length, broken = !done && kind !== "busy";
  if (broken) return ob({ step: 3, later: "ctl-finish", art: bigMark(kind, { "control.wifi": "wifi", "control.pairAgain": "phonelink_setup", "fail.restart": "restart" }[title]), title: t(title), body: why ? t(why) : "",
    extra: title === "control.wifi" ? waiting(t("ob.wifi.wait")) : "", dock: button ? main(t(button), go) : "" });
  if (title === "control.airplane.ios") return ob({ step: 3, later: "ctl-finish", art: bigMark(), title: t(title), body: t("control.airplane.body"), extra: waiting(t("mcp.waitNetwork")) });
  return ob({ step: 3, later: done ? undefined : "ctl-finish",
    art: `<div class="drawn ob-art fill"><div class="target ${done ? "hit" : ""}"><span class="big"></span>${t(done ? "test.pressed" : "test.target.ios")}</div></div>`,
    title: t(done ? "ob.start.ready.ios" : "ob.start.title"), extra: done ? "" : waiting(t(READY[at])) });
}

// ---------- step 4: add it to an AI ----------
// Which AIs are named, and what was tried with each: docs/clients.md. [name, its page, the tag in the menu]
const AIS = {
  chatgpt: ["ChatGPT", "chatgpt.com/plugins", "ai.chatgpt"],
  claude: ["Claude", "claude.ai/customize/connectors", "ai.claude.ios"],
  gemini: ["Gemini", "gemini.google.com", "ai.gemini"], // Google takes the address only on a computer
  other: ["", "", "ai.other.body"],
};
/** Real screenshots of ChatGPT's page. With sign-in its "Authentication" stays as it is, so the picture of that field is not shown. */
const GPT = [["web", "add-menu", "shot.gpt.add", { en: [40, 16.6, 94, 21] }, 0], ["web", "form", "shot.gpt.url.ios", { en: [8.5, 48.2, 91.5, 52.8] }, 23.6], ["web", "form-bottom", "shot.gpt.create", { en: [51, 90.6, 92, 95.5] }, 66], ["web", "continue", "shot.gpt.go", { en: [13.5, 34, 85.5, 39.5] }, 10.4]];
/** The AIs whose page nobody has shot: three short lines. What a page asks for by itself (Continue, Add) is not told. */
const LINES = { claude: "guide.claude.1.ios", gemini: "guide.gemini.1.ios", other: "guide.other.1" };
const stepsBar = (now) => `<div class="steps">${[1, 2, 3, 4, 5].map((n) => `${n > 1 ? `<u class="${n <= now ? "done" : ""}"></u>` : ""}<i class="${n < now ? "done" : n === now ? "now" : ""}"></i>`).join("")}</div>`;
/**
 * One page. Its title is the choice of the AI (the last one used is already there), the button does what the app can do, and the page
 * goes on by itself: the AI asks to get in, the owner answers on this phone (`asking`), and it is connected.
 * `setup`: the same page as step 4 of the setup. `key`: the way without a question, for an AI that cannot sign in.
 */
function add(which = "chatgpt", { menu, help, setup, key, mode } = {}) {
  const [name] = AIS[which], chat = which === "chatgpt", other = which === "other", far = which === "gemini", values = { ai: name };
  if (mode === "done") return setup ? firstRequest({ which }) : flow("", `${bigMark()}${intro(t("add.done", values))}`, main(t("common.done"), "ai"));
  const here = setup ? "ob-add" : "add", id = (k) => (k === "chatgpt" ? here : `${here}-${k}`), wait = mode === "waiting";
  const top = `<div class="bar">${backBtn(setup ? "ob-vpn" : "ai")}${setup ? stepsBar(4) : `<div class="mid"></div>`}${setup ? `<button class="pill" data-go="ctl-finish">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>`;
  const art = chat ? photo(40, ...GPT) : `<div class="ob-art fill">${lines(LINES[which], "guide.other.2", "guide.other.3")}</div>`;
  // The title is the choice of the AI. The sentence is that of the picture in view.
  const title = `<h1 class="display choose" data-go="${id(which)}-menu"><span>${other ? t("guide.other.title") : t("guide.connect", values)}</span>${icon("updown", 26)}</h1>`;
  const words = chat ? said(...GPT.map(([, , step]) => t(step))) : "";
  const give = t(far ? "home.address.share.ios" : other ? "home.address.copy.ios" : "guide.open.ios", which === "chatgpt" ? { ai: "chatgpt.com" } : values), glyph = far ? "share" : "content_copy";
  const over = menu ? `<div class="over clear end" data-go="${id(which)}"><div class="menu" data-stay>${Object.entries(AIS).map(([k, [n, , note]]) => `<button data-go="${id(k)}"><b>${n || t("ai.other")}</b><span>${k === which ? icon("check", 20) : t(note)}</span></button>`).join("")}</div></div>`
    : key ? keySheet(`${id(which)}-waiting`, `${id(which)}-help`)
    : help ? helpSheet(id(which), [...(chat ? [[t("guide.noAdd.title"), t("guide.noAdd.body")]] : [[t("guide.more"), t(`guide.${which}.note.ios`)]]), [t("guide.noNumber"), `<u data-go="${id(which)}-key">${t("guide.useKey")}</u>`]], btn(t(far ? "home.address.copy.ios" : "guide.computer.ios"))) : "";
  return flow(top, `${art}<div class="intro">${title}${words}</div>`, act(wait ? btn(give, { glyph }) : main(give, `${id(which)}-waiting`, glyph), `${id(which)}-help`), { over });
}

// ---------- step 5: the first request, and the end ----------
/** Connected and the first request are one page: the check stands above what to ask. It waits until the AI has really called, and then it is the end. */
function firstRequest({ which = "chatgpt", help, passed } = {}) {
  if (passed) return ob({ step: 6, art: bigMark(), title: t("ob.try.done"), body: t("ob.done.keep.ios"), dock: main(t("common.continue"), "ob-away") }); // without the page about Wi-Fi: ob.done.home, to Control
  const other = which === "other", values = { ai: AIS[which][0] || t("ai.other") };
  return ob({ step: 5, back: "ob-add", later: "ctl-ready",
    art: `<div class="drawn ob-art fill"><div class="won">${node("passed")}<span>${t("add.done", values)}</span></div><p class="ask">${t("ob.try.prompt.ios")}</p></div>`,
    title: t(other ? "ob.try.title.other" : "ob.try.title", values), body: t("ob.try.body.ios"),
    dock: act(main(t(other ? "common.copy" : "guide.open.ios", values), "ob-try-done", "content_copy"), "ob-try-help"),
    over: help ? helpSheet("ob-try", [[t("ob.try.help"), `${t(`ob.try.help.${{ claude: "plus", other: "other" }[which] ?? "at"}`)} ${t("ob.try.help.unlocked")}`]]) : "" });
}

// ---------- after the end, optional: the shortcut that reconnects away from Wi-Fi ----------
// Only on an iPhone that can use mobile data. It comes last: the owner has just seen what is worth keeping, and nobody is sent to another
// app right before the step with the AI. Shortcuts doesn't come back by itself, and iOS doesn't say whether the shortcut was added.
/** From Wi-Fi to mobile data, and the line between them holds. */
const onward = () => `<div class="ob-art fill bridge held"><span>${icon("wifi", 30)}</span><i></i><span>${icon("signal_cellular_alt", 30)}</span></div>`;
/** `back`: after Shortcuts was opened. */
const leaveWifi = ({ back, help } = {}) => ob({ step: 6, later: back ? undefined : "ctl-ready", art: onward(), title: t("ob.away.title"), body: t(back ? "ob.away.back" : "ob.away.body"),
  dock: back ? main(t("common.done"), "ctl-ready") + quiet(t("reconnect.add"), "ob-away-back") : act(main(t("reconnect.add"), "ob-away-back"), "ob-away-help"),
  over: help ? helpSheet("ob-away", [[t("ob.away.help"), t("ob.away.help.body")], [t("ob.away.later"), t("ob.away.later.body")]]) : "" });

// ---------- the moment an AI connects ----------
/** The line, cut: the AI on one side, this iPhone on the other, and nothing between them until the owner answers. */
const bridge = () => `<div class="ob-art fill bridge"><span>${icon("forum", 30)}</span><i></i><span>${icon("smartphone", 30)}</span></div>`;
// The AI's sign-in page (the relay's) shows one number and sends the owner here. The phone shows that number among two others:
// who taps the right one has that page before them, and not a request that somebody else started with the same address.
// [name, where the access goes, whether the relay knows that name for that host]
const ASKERS = { chatgpt: ["ChatGPT", "chatgpt.com", true], computer: ["DeskHelper", "localhost", false], unknown: ["PhoneHelper", "phonehelper.app", false] };
/**
 * Over everything, whatever the owner is doing: the AI's page waits two minutes. One thing to do: tap the number, or say no.
 * `result`: "wrong" another number was tapped, "late" nobody answered in time. `from`: the page below, to which the answer leads.
 */
function asking(who = "chatgpt", { result, from = "add" } = {}) {
  const [name, host, sure] = ASKERS[who], values = { ai: name, host };
  const [yes, no] = { add: ["add-done", "add-waiting"], setup: ["ob-add-done", "ob-add-waiting"], control: ["ctl-connected", "ctl-ready"] }[from];
  const self = from === "add" ? (who === "chatgpt" ? "ask" : `ask-${who}`) : `${from === "setup" ? "ob" : "ctl"}-ask`;
  if (result) return flow("", `${bigMark("fail")}${intro(t(`ask.${result}`), t(`ask.${result}.body`, values))}`, main(t("ask.ok"), no));
  // A name that the relay has checked needs no address. Any other one does, in amber: it is the only thing that tells a stranger.
  const warn = sure ? "" : trouble("wait", "error", host === "localhost" ? t("signin.ask.local") : t("signin.ask.unsure", values));
  return flow("", `${bridge()}<div class="asking">${intro(t("signin.ask.title", values), t("ask.body"))}
    <div class="numbers">${["31", "47", "76"].map((n) => `<button data-go="${n === "47" ? yes : `${self}-wrong`}">${n}</button>`).join("")}</div>${warn}</div>`, btn(t("signin.ask.deny"), { go: no }));
}
/** It is in: the same page whether the Add page was open or not. */
const connected = (who, go) => flow("", `${bigMark()}${intro(t("add.done", { ai: ASKERS[who][0] }))}`, main(t("common.done"), go));
