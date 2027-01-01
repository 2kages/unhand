// Calls every tool as an AI does, through a relay on this computer, and looks at the phone from outside whether it
// really happened: node e2e.mjs <adb serial>
// It types, touches and closes apps, so it runs only on an emulator that was made for it, called pc-… See README.md.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { existsSync } from "node:fs";
import { homedir } from "node:os";

const serial = process.argv[2] ?? "";
const sdk = process.env.ANDROID_HOME ?? `${homedir()}/Library/Android/sdk`;
const adb = (...args) => execFileSync(existsSync(sdk) ? `${sdk}/platform-tools/adb` : "adb", ["-s", serial, ...args], { encoding: "utf8" }).trim();
const shell = (command) => adb("shell", command);
if (!/^emulator-\d+$/.test(serial) || !adb("emu", "avd", "name").startsWith("pc-")) throw new Error("Only for an emulator called pc-…: node e2e.mjs emulator-5554");

const APP = "com.twokages.unhand";
const wait = (ms) => new Promise((done) => setTimeout(done, ms));
const step = (name) => console.log(`ok  ${name}`);
async function until(what, isTrue, seconds = 5) {
  for (const end = Date.now() + seconds * 1000; Date.now() < end; await wait(200)) if (await isTrue()) return;
  assert.fail(`This did not happen: ${what}`);
}
const front = () => shell("dumpsys activity activities").match(/topResumedActivity=.* (\S+\/\S+) /)?.[1] ?? "";

// A web page that tells what arrives there.
const heard = [];
const last = (type) => heard.findLast((it) => it.type === type);
const page = `<!doctype html><title>Test page</title><meta name=viewport content="width=device-width,user-scalable=no">
<style>body{font:18px sans-serif;margin:16px;height:3000px}button,input{font:inherit;display:block;margin:8px 0;width:90%;height:44px}button.half,input.half{display:inline-block;width:44%}#pad{height:160px;background:#ddd;touch-action:none}</style>
<button id=b>Press me</button><button id=c class=half>Copy</button><button id=l class=half>Show later</button><p id=p></p>
<form><input id=name placeholder="Your name"><input id=later class=half placeholder="Second touch"><input id=never class=half placeholder="Out of reach"><input id=pass type=password placeholder="Password"><button style="display:none"></button></form><div id=pad role=img aria-label=Pad></div>
<script>const tell=(type,data)=>fetch("/heard",{method:"POST",body:JSON.stringify({type,data})});
b.onclick=()=>tell("tap");b.ondblclick=()=>tell("double");b.oncontextmenu=e=>{e.preventDefault();tell("long")};
l.onclick=()=>setTimeout(()=>p.textContent="Here it is",2500);
c.onclick=()=>{const f=document.createElement("textarea");f.value="from the page";document.body.append(f);f.select();document.execCommand("copy");f.remove();tell("copy")};
document.forms[0].onsubmit=e=>{e.preventDefault();tell("enter",document.getElementById("name").value)};pass.oninput=()=>tell("password",pass.value);
later.ontouchstart=e=>{if(!later.tries){later.tries=1;e.preventDefault();tell("miss")}};never.ontouchstart=e=>e.preventDefault();
let t;onscroll=()=>{clearTimeout(t);t=setTimeout(()=>tell("scroll",scrollY),200)};
let from;const at=e=>[...e.touches].map(t=>({x:t.clientX,y:t.clientY}));
pad.ontouchmove=e=>{e.preventDefault();from??=at(e);pad.now=at(e)};pad.ontouchend=()=>{if(from)tell("fingers",{from,to:pad.now});from=null};
tell("open")</script>`;
const server = createServer(async (request, response) => {
  if (request.method === "POST") {
    let body = "";
    for await (const part of request) body += part;
    heard.push(JSON.parse(body));
  }
  response.setHeader("Content-Type", "text/html; charset=utf-8");
  response.end(request.method === "POST" ? "" : page);
}).listen(0);
const url = `http://10.0.2.2:${server.address().port}/`;

// The service is switched on as the owner would do it in Settings. Chrome is not to ask its first questions.
shell("input keyevent WAKEUP; wm dismiss-keyguard; settings put system screen_off_timeout 1800000");
shell(`settings put secure enabled_accessibility_services ${APP}/${APP}.ControlService; settings put secure accessibility_enabled 1`);
shell("echo 'chrome --disable-fre --no-first-run --no-default-browser-check' > /data/local/tmp/chrome-command-line; am set-debug-app --persistent com.android.chrome; pm grant com.android.chrome android.permission.POST_NOTIFICATIONS; am force-stop com.android.chrome; am force-stop com.android.settings");
const address = shell(`am broadcast -n ${APP}/.AddressReceiver`).match(/data="(.+)"/)[1].replace("10.0.2.2", "127.0.0.1");

/** The answer to one tool call. [ok]: whether it is to go well. */
async function call(tool, args = {}, ok = true) {
  const request = { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: `phone_${tool}`, arguments: args } };
  const response = await fetch(address, { method: "POST", headers: { "Content-Type": "application/json", Accept: "application/json, text/event-stream" }, body: JSON.stringify(request) });
  const { result } = await response.json();
  const text = result.content.filter((it) => it.type === "text").map((it) => it.text).join("\n");
  assert.equal(!result.isError, ok, `${tool} ${JSON.stringify(args)}: ${text}`);
  return { text, image: result.content.find((it) => it.type === "image")?.data };
}
const touch = (action, more) => call("touch", { action, ...more });

try {
  await until("the phone is connected", () => call("read").catch(() => null), 30);
  step("the phone is connected to the relay");

  assert.match((await call("apps")).text, /Chrome.*Settings/);
  assert.match((await call("open", { app: "Settings" })).text, /App: Settings/);
  assert.match(front(), /^com\.android\.settings\//);
  const main = front();
  assert.match((await touch("tap", { text: "Network & internet" })).text, /VPN/);
  assert.notEqual(front(), main);
  assert.match((await call("button", { button: "back" })).text, /Connected devices/);
  assert.equal(front(), main);
  step("lists apps, opens one, taps a row, goes back");

  const { image, text } = await call("screenshot");
  const jpeg = Buffer.from(image, "base64");
  const size = jpeg.indexOf(Buffer.from([0xff, 0xc0]));
  const [height, width] = [jpeg.readUInt16BE(size + 5), jpeg.readUInt16BE(size + 7)];
  assert.ok(Math.max(width, height) === 1280 && jpeg.length > 15_000 && text.includes(`screen ${width}x${height}`));
  step("takes a screenshot, in the coordinates of the listing");

  await call("open", { app: "Chrome", url });
  await until("the page is open", () => last("open"), 20);
  const { text: shown } = await call("wait", { text: "Press me" });
  await touch("tap", { el: +shown.match(/\[(\d+)\] "Press me"/)[1] });
  await until("a tap", () => last("tap"));
  await touch("double_tap", { text: "Press me" });
  await until("a double tap", () => last("double"));
  await touch("long_press", { text: "Press me" });
  await until("a long press", () => last("long"));
  step("taps, taps twice and presses long in a web page");

  const name = (await call("read")).text.match(/\[(\d+)\] .*Your name/)[1];
  await call("type", { el: +name, text: "Phở & café" });
  await call("type", { text: " 24/7", append: true, enter: true });
  await until("text and Enter", () => last("enter")?.data === "Phở & café 24/7");
  const fields = (await call("read")).text;
  const [later, never, pass] = ["Second touch", "Out of reach", "Password"].map((hint) => +fields.match(new RegExp(`\\[(\\d+)\\] .*${hint}`))[1]);
  assert.match((await call("type", { el: later, text: "May 1" })).text, /"Second touch" text field \(value "May 1"/);
  assert.ok(last("miss"));
  const count = heard.length;
  const lost = (await call("type", { el: never, text: "lost", enter: true }, false)).text;
  assert.match(lost, /nothing was typed/);
  assert.match(lost, /value "May 1"/);
  assert.ok(!lost.includes('"lost"') && heard.length === count);
  step("types only into the wanted field when a touch misses");
  assert.match((await call("type", { el: pass, text: "secret" }, false)).text, /password/);
  assert.ok(!last("password"));
  step("types into a web page, adds to it, presses Enter, and leaves passwords alone");

  await call("button", { button: "back" }); // puts the keyboard away
  const pad = (await call("read")).text.match(/"Pad" .*@(\d+),(\d+)/).slice(1).map(Number);
  await touch("drag", { x: pad[0] - 100, y: pad[1], x2: pad[0] + 100, y2: pad[1] });
  await until("a drag", () => last("fingers")?.data.to[0].x - last("fingers")?.data.from[0].x > 60);
  const gap = ([a, b]) => (a && b ? Math.abs(a.x - b.x) : 0);
  await touch("zoom_in", { x: pad[0], y: pad[1] });
  await until("two fingers that move apart", () => gap(last("fingers").data.to) > gap(last("fingers").data.from) + 50);
  await touch("zoom_out", { x: pad[0], y: pad[1] });
  await until("two fingers that come together", () => gap(last("fingers").data.from) > gap(last("fingers").data.to) + 50);
  step("drags and zooms");

  await touch("scroll", { direction: "down", times: 2 });
  await until("the page went down", () => last("scroll")?.data > 400);
  await touch("scroll", { direction: "up", times: 4 });
  await until("and up again", () => last("scroll")?.data === 0);
  step("scrolls");

  await touch("tap", { text: "Show later" });
  assert.match((await call("wait", { text: "Here it is", seconds: 10 })).text, /Here it is/);
  await touch("tap", { text: "Copy" });
  await until("the page copied", () => last("copy"));
  assert.match((await call("clipboard")).text, /from the page/);
  await call("clipboard", { text: "from the AI" });
  assert.match((await call("clipboard")).text, /from the AI/);
  step("waits for something, reads what another app has copied, and copies");

  await call("close", { app: "Chrome" });
  assert.doesNotMatch(shell("dumpsys activity recents"), /Recent #\d+: .*com\.android\.chrome/);
  step("closes an app");

  assert.match((await call("button", { button: "notifications" })).text, /otification/);
  await call("button", { button: "back" });
  assert.match((await call("button", { button: "control_center" })).text, /Internet|Bluetooth/);
  await call("button", { button: "home" });
  assert.match(front(), /launcher/i);
  await call("button", { button: "lock" });
  await until("the screen is off", () => shell("dumpsys power").includes("mWakefulness=Asleep") || shell("dumpsys power").includes("mWakefulness=Dozing"));
  assert.match((await call("read", {}, false)).text, /locked/);
  shell("input keyevent WAKEUP; wm dismiss-keyguard");
  await until("the phone can be read again", () => call("read").catch(() => null), 10);
  step("presses the phone's buttons, and says so when it is locked");

  const long = call("wait", { text: "This never comes", seconds: 30 }, false);
  await wait(1500);
  const frame = shell("dumpsys window windows").split("Window #").find((it) => it.includes(`package=${APP}`) && /ty=ACCESSIBILITY_OVERLAY/.test(it)).match(/ frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\]/).slice(1).map(Number);
  const start = Date.now();
  shell(`input tap ${(frame[0] + frame[2]) / 2} ${(frame[1] + frame[3]) / 2}`);
  assert.match((await long).text, /switched it off/);
  assert.ok(Date.now() - start < 3000);
  assert.match((await call("read", {}, false)).text, /switched it off/);
  shell(`am broadcast -n ${APP}/.AddressReceiver`);
  await until("it goes on", () => call("read").catch(() => null), 15);
  step("the Stop bar stops a command at once, and shuts AIs out until the owner turns it on again");
} finally {
  server.close();
  shell("am clear-debug-app; rm -f /data/local/tmp/chrome-command-line");
}
console.log("All of it works.");
