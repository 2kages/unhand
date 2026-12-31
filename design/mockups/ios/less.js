// Setup and the connect question with far fewer words. APPROVED by the owner on 2026-12-31; it replaces setup.js and `add` in screens.js once its words are in copy.json.
// One page: one picture, a short title, at most one sentence, one button. Everything else is behind "?", and what iPhone itself leads through is not told.
const ask4 = (go) => `<button class="round q" data-go="${go}" aria-label="${t("common.help")}">?</button>`;
/** The main button, and "?" beside it where there is something to ask. */
const act = (button, help) => (help ? `<div class="act">${button}${ask4(help)}</div>` : button);
/** Questions only; a tap opens the answer and closes the one before. `more`: a button for what somebody came here to do. */
const helpSheet = (shut, items, more = "") => sheet(`<div class="qas">${items.map(([title, body]) => `<details class="more" name="q"><summary>${title}${icon("chevron_right", 18)}</summary><p>${body}</p></details>`).join("")}</div>${more}`, shut);
/** What the app does, in one picture: a wish, and the phone that is being tapped. No words of an app in it. */
const wish = () => `<div class="drawn ob-art fill wish"><p class="ask">${t("ob.demo.ask.ios")}</p><div class="hand"><div class="snap"><i class="road" style="top:300px"></i><i class="road" style="top:470px;rotate:32deg"></i><i class="road" style="top:150px;rotate:74deg;left:120px"></i><i class="pin" style="top:250px;left:90px"></i><i class="pin" style="top:120px;left:290px"></i><i class="touch"></i></div></div></div>`;
/** One real picture, or a few to swipe, as large as the room allows. `span`: how much of the screenshot's height is in view, in %. */
const photo = (span, ...list) => `<div class="ob-art single" style="--ar:${100 / (SHOT[list[0][0]] * span)}"><div class="reel">${list.map(([kind, file, , mark, start = 0]) => {
  const from = start[lang ? "vi" : "en"] ?? start;
  const [x, y, x2, y2] = mark[lang ? "vi" : "en"] ?? mark.en, ratio = SHOT[kind], top = Math.max(0, Math.min(from, 100 - span));
  return `<figure><div class="cut"><div class="pic" style="--mid:${((y + y2) / 2 - top) / span}"><img src="${SHOTS}${kind}/${kind === "web" ? "" : lang ? "vi/" : "en/"}${file}.webp" style="margin-top:${-top * ratio}%" alt=""><i class="mark" style="left:${x}%;top:${((y - top) / span) * 100}%;width:${x2 - x}%;height:${((y2 - y) / span) * 100}%"></i></div></div></figure>`;
}).join("")}</div>${list.length > 1 ? `<div class="dots">${list.map((_, i) => `<i class="${i ? "" : "on"}"></i>`).join("")}</div>` : ""}</div>`;
/** The sentence of each picture; only that of the one in view shows. */
const said = (...texts) => `<div class="said">${texts.map((text) => `<p class="lead">${text}</p>`).join("")}</div>`;
// In Settings one picture holds one thing to tap, cut close around it: no keyboard, none of Apple's small print.
const NEAR = 24, PASTE = ["ios", "settings-search-paste", "", SEARCH[3], 42.6];
const SWITCH = ["ios", "rebuilt-developer-mode-off", "", { en: [73.5, 18.6, 90.2, 22.3] }, 0.4];
const RESTART = ["ios", "rebuilt-restart-sheet", "", { en: [13, 55.2, 49.5, 60.8], vi: [13, 57.1, 49.5, 62.7] }, { en: 39.4, vi: 39.7 }];
const ROW = ["ios", "rebuilt-developer-mode-on", "", { en: [5, 39.3, 95, 45.2], vi: [5, 41.4, 95, 47.4] }, { en: 34.6, vi: 36.8 }];

const L = {
  welcome: ({ over, old, langs, waits } = {}) => ob({ bar: `<div class="bar">${brand()}<button class="pill lang" data-go="ob-welcome-lang">${icon("language", 18)}${t("settings.language.value")}</button></div>`, art: old ? bigMark("wait", "restart") : wish(),
    title: old ? t("ob.old.title") : t("ob.welcome.title.ios"), body: old ? t("ob.old.body") : "",
    dock: old ? main(t("common.openSettings")) : (waits ? busyMain() : main(t("ob.welcome.start.ios"), "ob-local-prompt")) + quiet(t("ob.welcome.which.ios"), "ob-which"), over: langs ? languageSheet("ob-welcome") : over }),
  which: () => L.welcome({ over: sheet(`<h2>${t("which.title")}</h2>${card([["ChatGPT", "smartphone"], ["Claude Code", "code"], ["Codex", "code"], [t("which.other"), "forum"]].map(([name, glyph]) => `<div class="row">${icon(glyph)}<div><b>${name}</b></div></div>`).join(""))}<p class="lead small">${t("which.chatgpt")}</p>${btn(t("which.check"))}`, "ob-welcome") }),
  // iPhone's own question comes over the first page, with our reason in it. Only a "no" gets a page.
  local: () => L.welcome({ waits: true, over: alertBox(t("ob.pair.ask"), t("sys.localNetwork"), [[t("ob.ask.deny"), "", "ob-local-refused"], [t("ob.ask.allow"), "", "ob-dev"]], { system: true }) }),
  wifi: (step, back) => ob({ step, back, art: bigMark("wait", "wifi"), title: t("ob.wifi.title"), extra: waiting(t("ob.wifi.wait")) }),
  dev: ({ help } = {}) => ob({ step: 1, back: "ob-welcome", art: photo(NEAR, PASTE, SWITCH, RESTART), title: t("ob.dev.title"),
    extra: said(t("ob.dev.step.paste"), t("ob.dev.step.switch"), t("ob.dev.step.restart")),
    dock: act(main(t("ob.dev.go"), "ob-pair"), "ob-dev-waiting-help"),
    over: help ? helpSheet("ob-dev", [[t("ob.pair.missing.title"), t("ob.pair.missing.body")], [t("ob.dev.why.title"), t("ob.dev.why.body")]], btn(t("ob.dev.already.ios"), { go: "ob-pair" })) : "" }),
  pair: ({ help, problem, again } = {}) => ob({ step: 2, back: "ob-dev", bar: again ? bar("", { to: "set" }) : undefined, art: photo(NEAR, PASTE, ROW), title: t(again ? "settings.pairAgain" : "ob.pair.title"),
    body: problem ? t("why.stopped") : "", extra: problem ? "" : said(t("ob.pair.step.paste"), t("ob.pair.step.row")),
    dock: act(main(t("common.openSettings"), again ? "set" : "ob-vpn"), again ? undefined : "ob-pair-waiting-help"),
    over: help ? helpSheet("ob-pair", [[t("ob.pair.missing.title"), t("ob.pair.missing.body")]]) : "" }),
  vpn: ({ help, prompt } = {}) => ob({ step: 3, back: "ob-pair", art: emblem("vpn_key"), title: t("ob.vpn.title"), body: t("ob.vpn.body"),
    dock: act(main(t("ob.vpn.go"), "ob-vpn-prompt"), "ob-vpn-help"),
    over: prompt ? alertBox(t("ob.vpn.ask"), t("ob.vpn.ask.body"), [[t("ob.ask.deny"), "", "ob-vpn-refused"], [t("ob.ask.allow"), "", "ob-start"]], { system: true }) : help ? helpSheet("ob-vpn", [[t("ob.vpn.other.title"), t("ob.vpn.other.body")], [t("ob.vpn.warns.title"), t("ob.vpn.warns.body")]]) : "" }),
  ready: () => ob({ step: 3, art: `<div class="drawn ob-art fill"><div class="target hit"><span class="big"></span>${t("test.pressed")}</div></div>`, title: t("ob.start.ready.ios") }), // goes on by itself
  add(which = "chatgpt", { menu, help, setup, key, mode } = {}) {
    const [name, command] = AIS[which], chat = which === "chatgpt", other = which === "other", values = { ai: name };
    if (mode === "done") return setup ? L.first() : flow("", `${bigMark()}${intro(t("add.done", values))}`, main(t("common.done"), "ai"));
    const here = setup ? "ob-add" : "add", id = (k) => (k === "chatgpt" ? here : `${here}-${k}`), wait = mode === "waiting";
    const top = `<div class="bar">${backBtn(setup ? "ob-vpn" : "ai")}${setup ? stepsBar(4) : `<div class="mid"></div>`}${setup ? `<button class="pill" data-go="ctl-finish">${t("common.later")}</button>` : `<span class="gap"></span>`}</div>`;
    const art = chat ? photo(40, ...GPT) : other ? `<div class="ob-art fill"><div class="ob-art lines"><ol>${[t("guide.other.1"), t("guide.other.2"), t("guide.other.3")].map((s, i) => `<li><i>${i + 1}</i><span>${s}</span></li>`).join("")}</ol></div></div>` : `<div class="ob-art fill"><div class="cmd boxed">${command.replace(/-/g, "-\u2060").replace(" https", "\nhttps")}</div></div>`;
    // The title is the choice of the AI. The sentence is that of the picture in view.
    const title = `<h1 class="display choose" data-go="${id(which)}-menu"><span>${other ? t("guide.other.title") : t("guide.connect", values)}</span>${icon("updown", 26)}</h1>`;
    const words = chat ? said(...GPT.map(([, , step]) => t(step))) : other ? "" : `<p class="lead">${t("guide.command.title")}</p>`;
    const give = chat ? t("guide.open.ios") : other ? t("home.address.copy.ios") : t("guide.command.send.ios"), glyph = chat || other ? "content_copy" : "share";
    const over = menu ? `<div class="over clear end" data-go="${id(which)}"><div class="menu" data-stay>${Object.entries(AIS).map(([k, [n, , note]]) => `<button data-go="${id(k)}"><b>${n || t("ai.other")}</b><span>${k === which ? icon("check", 20) : t(note)}</span></button>`).join("")}</div></div>`
      : key ? L.key(`${id(which)}-waiting`, `${id(which)}-help`)
      : help ? helpSheet(id(which), [...(chat ? [[t("guide.noAdd.title"), t("guide.noAdd.body")]] : [[t("guide.more"), t(other ? "guide.other.note.ios" : `guide.${which}.note.ios`)]]), [t("guide.noNumber"), `<u data-go="${id(which)}-key">${t("guide.useKey")}</u>`]], chat || other ? btn(t("guide.computer.ios")) : btn(t("guide.command.copy"))) : "";
    return flow(top, `${art}<div class="intro">${title}${words}</div>`, act(wait ? btn(give, { glyph }) : main(give, `${id(which)}-waiting`, glyph), `${id(which)}-help`), { over });
  },
  key: (go, shut) => sheet(`<h2>${t("ai.keyAddress")}</h2><div class="address">${KEYED}</div><p class="lead">${t("key.how")}</p>${trouble("wait", "error", t("key.warn"))}${main(t("home.address.copy.ios"), go, "content_copy")}`, shut),
  // Connected and the first request are one page: the check stands above what to ask.
  first: ({ help } = {}) => ob({ step: 5, back: "ob-add", later: "ctl-ready",
    art: `<div class="drawn ob-art fill"><div class="won">${node("passed")}<span>${t("add.done")}</span></div><p class="ask">${t("ob.try.prompt.ios")}</p></div>`,
    title: t("ob.try.title"), body: t("ob.try.body.ios"), dock: act(main(t("guide.open.ios"), "ob-try-done", "content_copy"), "ob-try-help"),
    over: help ? helpSheet("ob-try", [[t("ob.try.help"), `${t("ob.try.help.at")} ${t("ob.try.help.unlocked")}`]]) : "" }),
  asking(who = "chatgpt", { from = "add" } = {}) {
    const [name, host, sure] = ASKERS[who], values = { ai: name, host };
    const [yes, no] = { add: ["add-done", "add-waiting"], setup: ["ob-add-done", "ob-add-waiting"], control: ["ctl-connected", "ctl-ready"] }[from];
    const self = from === "add" ? (who === "chatgpt" ? "ask" : `ask-${who}`) : `${from === "setup" ? "ob" : "ctl"}-ask`;
    // A name that the relay has checked needs no address. Any other one does, in amber: it is the only thing that tells a stranger.
    const warn = sure ? "" : trouble("wait", "error", host === "localhost" ? t("signin.ask.local") : t("signin.ask.unsure", values));
    return flow("", `${bridge()}<div class="asking">${intro(t("signin.ask.title", values), t("ask.body"))}
      <div class="numbers">${["31", "47", "76"].map((n) => `<button data-go="${n === "47" ? yes : `${self}-wrong`}">${n}</button>`).join("")}</div>${warn}</div>`, btn(t("signin.ask.deny"), { go: no }));
  },
  getting: (line) => ob({ step: 3, later: "ctl-finish", art: `<div class="drawn ob-art fill"><div class="target"><span class="big"></span>${t("test.target.ios")}</div></div>`, title: t("ob.start.title"), extra: waiting(line) }),
  refused(title, id) { const ai = { "ask-claudecode": "Claude Code", "ask-unknown": "PhoneHelper" }[id] ?? "ChatGPT";
    return flow("", `${bigMark("fail")}${intro(t(title), t(title === "ask.late" ? "ask.late.body" : "ask.wrong.body", { ai }))}`, main(t("ask.ok"), id.startsWith("ob") ? "ob-add-waiting" : id.startsWith("ctl") ? "ctl-ready" : "add-waiting")); },
  done: () => ob({ step: 6, art: bigMark(), title: t("ob.try.done"), body: t("ob.done.keep.ios"), dock: main(t("ob.done.home"), "ctl-ready") }),
  /** Something broke: the mark, what it is, what to do. */
  stop: (kind, glyph, title, body, dock = "", extra = "") => ob({ step: 3, later: "ctl-finish", art: bigMark(kind, glyph), title: t(title), body, dock, extra }),
};

/** State → its draft. States that are not here look the same in both. */
const LESS = {
  "ob-welcome": () => L.welcome(), "ob-welcome-lang": () => L.welcome({ langs: true }), "ob-welcome-old": () => L.welcome({ old: true }), "ob-which": () => L.which(),
  "ob-local": () => L.local(), "ob-local-prompt": () => L.local(), "ob-local-wifi": () => L.wifi(1, "ob-welcome"),
  "ob-dev": () => L.dev(), "ob-dev-waiting": () => L.dev(), "ob-dev-why": () => L.dev({ help: true }), "ob-dev-waiting-help": () => L.dev({ help: true }),
  "ob-pair": () => L.pair(), "ob-pair-waiting": () => L.pair(), "ob-pair-waiting-help": () => L.pair({ help: true }), "ob-pair-wifi": () => L.wifi(2, "ob-dev"), "ob-pair-stopped": () => L.pair({ problem: true }),
  "set-pair": () => L.pair({ again: true }), "set-pair-waiting": () => L.pair({ again: true }),
  "ob-vpn": () => L.vpn(), "ob-vpn-help": () => L.vpn({ help: true }), "ob-vpn-prompt": () => L.vpn({ prompt: true }),
  "ob-start-image": () => L.getting(t("ob.start.image")), "ob-test": () => L.getting(t("ob.start.test.ios")),
  "ob-start-restart": () => L.stop("wait", "restart", "fail.restart", t("why.restart")),
  "ob-start-wifi": () => L.stop("wait", "wifi", "control.wifi", t("why.mobile-data.ios"), "", waiting(t("ob.wifi.wait"))),
  ...Object.fromEntries(["ask", "ob-ask", "ctl-ask", "ask-claudecode", "ask-unknown"].map((id) => [`${id}-wrong`, () => L.refused("ask.wrong", id)])), "ask-late": () => L.refused("ask.late", "ask"), "ob-test-passed": () => L.ready(),
  "ob-try": () => L.first(), "ob-try-help": () => L.first({ help: true }), "ob-try-done": () => L.done(),
  ...Object.fromEntries(["ob-", ""].flatMap((pre) => Object.keys(AIS).flatMap((k) => ["", "menu", "waiting", "help", "key", "done"].map((s) => {
    const id = [`${pre}add`, k === "chatgpt" ? "" : k, s].filter(Boolean).join("-");
    return [id, () => L.add(k, { setup: !!pre, menu: s === "menu", help: s === "help", key: s === "key", mode: s === "waiting" || s === "done" ? s : undefined })];
  })).filter(([id]) => screen(id)))),
  "ob-ask": () => L.asking("chatgpt", { from: "setup" }), "ctl-ask": () => L.asking("chatgpt", { from: "control" }), ask: () => L.asking(), "ask-claudecode": () => L.asking("claudecode"), "ask-unknown": () => L.asking("unknown"),
};
// "Talk to AI" stays the title of its page; the button under it says less.
for (const [id, , built] of ALL) if (id.startsWith("talk") && id !== "talk-away") LESS[id] = () => built().replace(`${t("home.talk")}</button>`, `${t("talk.go")}</button>`);
/** Ready goes on by itself. */
const LESS_AUTO = { "ob-test-passed": ["ob-add", 1800] };

/** The approved words, until copy.json has them. */
const LESS_WORDS = {
  "common.help": ["Help", "Trợ giúp"],
  "ob.demo.ask.ios": ["Find me a café.", "Tìm quán cà phê."],
  "ob.welcome.title.ios": ["Your AI can use your phone", "AI dùng được điện thoại của bạn"],
  "ob.old.body": ["Update it in Settings › General › Software Update.", "Cập nhật trong Cài đặt › Cài đặt chung › Cập nhật phần mềm."],
  "ob.welcome.start.ios": ["Start", "Bắt đầu"],
  "ob.welcome.which.ios": ["Which AIs?", "AI nào?"],
  "which.other": ["Other MCP apps", "AI khác nhận MCP"],
  "which.chatgpt": ["ChatGPT needs “Add custom MCP server”.", "ChatGPT cần có “Add custom MCP server”."],
  "which.check": ["Check mine", "Kiểm tra"],
  "ob.dev.step.paste": ["Tap Search, then Paste.", "Bấm Tìm kiếm, rồi Dán."],
  "ob.dev.step.switch": ["Open {page}, switch it on.", "Mở {page}, gạt bật."],
  "ob.dev.step.restart": ["Restart, then open Unhand again.", "Khởi động lại, rồi mở lại Unhand."],
  "ob.pair.missing.body": ["Wait 10 seconds, then reopen Settings.", "Chờ 10 giây rồi mở lại Cài đặt."],
  "ob.dev.why.body": ["You don’t need to be.", "Không sao cả."],
  "ob.pair.step.paste": ["Tap Search, then Paste again.", "Bấm Tìm kiếm, lại Dán."],
  "ob.pair.step.row": ["Tap Pair with Unhand.", "Bấm dòng có chữ Unhand."],
  "ob.vpn.body": ["Your internet doesn’t go through it.", "Mạng của bạn không đi qua VPN này."],
  "ob.vpn.other.body": ["Only one runs at a time.", "Mỗi lúc chỉ chạy một cái."],
  "ob.vpn.warns.title": ["iPhone warns me?", "iPhone cảnh báo?"],
  "ob.vpn.warns.body": ["Every VPN gets that warning.", "VPN nào cũng vậy."],
  "guide.other.1": ["Find “Custom MCP server”", "Tìm “Custom MCP server”"],
  "guide.other.2": ["Paste the address", "Dán địa chỉ"],
  "guide.other.3": ["Tap its number here", "Bấm số nó hiện"],
  "guide.open.ios": ["Open {ai}", "Mở {ai}"],
  "home.address.copy.ios": ["Copy address", "Chép địa chỉ"],
  "guide.noAdd.title": ["Can’t find “Add custom”?", "Không thấy “Add custom”?"],
  "guide.noAdd.body": ["This account can’t add it yet.", "Tài khoản này chưa thêm được."],
  "guide.noNumber": ["No number shows?", "Không hiện số?"],
  "guide.useKey": ["Use the key", "Dùng chìa khoá"],
  "guide.computer.ios": ["On computer", "Trên máy tính"],
  "key.how": ["Choose No authentication.", "Chọn No authentication."],
  "key.warn": ["Anyone with it can use your phone.", "Ai có nó cũng dùng được máy bạn."],
  "ob.try.prompt.ios": ["Use Unhand to open Maps.", "Dùng Unhand mở Bản đồ."],
  "ob.try.body.ios": ["In a new chat.", "Trong chat mới."],
  "signin.ask.local": ["On a computer. Name not checked.", "Trên máy tính, chưa kiểm tra tên."],
  "ask.body": ["Tap the number it shows.", "Bấm số nó hiện."],
  "ob.done.keep.ios": ["Don’t swipe this app closed.", "Đừng vuốt đóng app này."],
  "ob.start.image": ["Downloading Apple’s tools, 20 MB", "Đang tải công cụ của Apple, 20 MB"],
  "ob.start.test.ios": ["Don’t touch the screen.", "Đừng chạm vào màn hình."],
  "why.restart": ["Then open Unhand again.", "Xong thì mở lại Unhand."],
  "why.mobile-data.ios": ["Or turn on Airplane Mode until Unhand connects.", "Hoặc bật Chế độ máy bay tới khi nối được."],
  "talk.go": ["Start talking", "Nói chuyện"],
  "signin.ask.unsure": ["From {host}. Name not checked.", "Từ {host}, chưa kiểm tra tên."],
  "ask.wrong.body": ["Start again in {ai}.", "Bắt đầu lại từ {ai}."],
  "ask.late.body": ["Start again in {ai}.", "Bắt đầu lại từ {ai}."],
  "ob.dev.already.ios": ["Already on", "Đã bật"],
  "ob.vpn.go": ["Add VPN", "Thêm VPN"],
  "guide.command.send.ios": ["Send command", "Gửi lệnh"],
  "home.test.ios": ["Test connection", "Kiểm tra"],
  "test.target.ios": ["Test button", "Nút thử"],
  "mcp.allow": ["Allow AIs", "Cho phép AI"],
  "home.finish.go": ["Connect AI", "Kết nối AI"],
  "ai.history": ["View history", "Xem lịch sử"],
  "home.address.share.ios": ["Send address", "Gửi địa chỉ"],
  "manual.go": ["Show steps", "Xem cách"],
  "vocal.go": ["Open Settings", "Mở Cài đặt"],
  "signin.remove": ["Remove access", "Gỡ quyền"],
  "setup.go": ["Auto setup", "Tự cài đặt"],
  "setup.self": ["Do manually", "Tự làm"],
  // the same labels on pages that are not redrawn yet
  "guide.command.send": ["Send command", "Gửi lệnh"], "home.test": ["Test connection", "Kiểm tra"], "test.target": ["Test button", "Nút thử"], "home.address.share": ["Send address", "Gửi địa chỉ"],
};
const BUILT_WORDS = Object.fromEntries(Object.keys(LESS_WORDS).map((key) => [key, COPY[key]]));
const useWords = (less) => Object.assign(COPY, less ? LESS_WORDS : BUILT_WORDS);
