// node site/build.mjs: makes site/dist/ from visitors.mjs, pages/, parts/, notes.json and site.css. The phone in the pages is the app's own mockup (design/mockups/ios/).
// --live, for a deploy: stops if a film is missing. Without it the drawn phone stands there, as the films are not in git.
// In a template, {{ … }} is JavaScript: it sees config.mjs and the functions handed to `context` below. No script reaches the visitor.
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import vm from "node:vm";
import { films, pages, site } from "./config.mjs";
import visitors, { asked } from "./visitors.mjs";
import privacy from "./privacy.mjs";

const here = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(here(path), "utf8");
const DIST = here("dist/");
const plain = (html) => html.replace(/<[^>]+>/g, "").replaceAll('"', "&quot;");

// ---------- the drawn phone ----------
const app = vm.createContext({});
for (const file of ["copy", "icons", "ios/screens"]) vm.runInContext(read(`../design/mockups/${file}.js`), app);
/** The app's History with one conversation in it. calls: [time, what it did, why]. */
const conversation = vm.runInContext(`(title, client, calls) => inner("history", bar("", { to: "his", right: '<button class="round">' + icon("share", 21) + "</button>" }),
  '<div class="head2"><p class="title">' + title + '</p><p class="lead">' + client + " · " + t("history.steps", { n: calls.length }) + "</p></div>" +
  card('<div class="steps-list">' + calls.map(([time, did, why], i) => part(i ? "" : "none", node("dot"), i < calls.length - 1 ? "" : "none",
    '<div class="kv"><span>' + did + '</span><span class="stamp">' + time + '</span></div><p class="say">' + why + "</p>")).join("") + "</div>"))`, app);
/** The address of a file, with a mark in its name that changes with it, so that nobody keeps an older one. In the name and not behind a "?": while a
 *  deploy spreads, a server that has the old site would answer that with the old file, and caches would keep it. */
const used = new Map();
const marked = (path) => {
  const name = path.replace(/\.(\w+)$/, `.${createHash("sha256").update(readFileSync(here(path))).digest("hex").slice(0, 8)}.$1`);
  used.set(name, path);
  return `/${name}`;
};
const LINE = "An illustration with made-up data, not a recording.";
/** What the visitor asks, the phone's list of what the AI did, and the answer. Always with the line that says what it is. */
const demo = ({ you, answer, calls, client = "ChatGPT" }) => `<figure class="demo">
    <p class="bubble you">“${you}”</p>
    <div class="glass"><div class="device" role="img" aria-label="The app’s list of what the AI did: ${plain(calls.map(([, did]) => did).join(", "))}."><div inert><i class="keys"></i><i class="rim"></i><div class="screen"><div class="phone ios">${conversation(you, client, calls)}</div></div></div></div></div>
    <p class="bubble">“${answer}”</p>
  </figure>
  <p class="fine under-demo">${LINE}</p>`;
/** The film of this page, once there is one, takes the place of the drawing. Always with the line that says how it was made. */
const MADE = "The people are made with AI, the voices by a computer. What happens on the phone is a real run by an AI (Claude), sped up, in Apple’s iPhone simulator, not on a real iPhone.";
const absent = new Set();
const film = (name, instead) => {
  const file = pages[name]?.film ?? name, about = films[file];
  if (!about) return instead;
  if (!about.shows || !about.apps) throw new Error(`config.mjs: the film ${file} needs \`shows\` and \`apps\``);
  const missing = ["mp4", "webm", "jpg"].filter((end) => !existsSync(here(`media/${file}.${end}`)));
  if (missing.length && process.argv.includes("--live")) throw new Error(`site/media/${file}: ${missing.join(", ")} missing`);
  if (missing.length) return absent.add(file), instead;
  const at = (end) => marked(`media/${file}.${end}`);
  const [w, h] = about.ratio.split("/").map(Number);
  return `<video class="film" style="--shape:${w / h}" width="${w * 120}" height="${h * 120}" controls playsinline preload="metadata" poster="${at("jpg")}" aria-label="${plain(about.shows)}"><source src="${at("webm")}" type='video/webm; codecs="vp9, opus"'><source src="${at("mp4")}" type="video/mp4"></video>
  <p class="fine under-demo">${MADE} ${about.apps}</p>`;
};
const hasFilm = (name) => film(name, "") !== "";
const photo = (file, alt, eager) => {
  if (!existsSync(here(`photos/${file}.webp`))) throw new Error(`site/photos/${file}.webp is missing`);
  return `<img src="${marked(`photos/${file}.webp`)}" alt="${plain(alt)}" width="1248" height="832" ${eager ? "" : `loading="lazy" `}decoding="async">`;
};

// ---------- templates ----------
const wordmark = read("../design/brand/wordmark-light.svg").replaceAll("#171717", "currentColor");
const notes = JSON.parse(read("notes.json"));
/** The pages that are built, and listed on the main page. */
const shown = Object.entries(visitors).filter(([, p]) => !p.hidden), hidden = Object.keys(visitors).filter((name) => visitors[name].hidden);
const context = vm.createContext({ site, visitors, shown, asked, wordmark, demo, film, hasFilm, marked, photo });
const fill = (text) => text.replace(/\{\{([\s\S]+?)\}\}/g, (_, code) => vm.runInContext(`(${code})`, context));
const include = (file, values = {}) => fill(Object.assign(context, values) && read(`parts/${file}.html`));
let told;
const note = (...keys) => keys.map((key) => { if (!notes[key]) throw new Error(`notes.json has no ${key}`); told.add(key); return `<li>${fill(notes[key])}</li>`; }).join("\n");
Object.assign(context, { include, note, text: (key) => fill(notes[key]) });

// ---------- styles ----------
/** Of the mockups' styles only what the drawn phone uses, and only inside of it. */
const phoneCss = (html) => {
  const has = new Set([...html.matchAll(/class="([^"]*)"/g)].flatMap(([, all]) => all.split(/\s+/)));
  const source = ["tokens.css", "mockup.css", "ios/ios.css"].map((file) => read(`../design/mockups/${file}`)).join("\n").replace(/\/\*[\s\S]*?\*\//g, "").replace(/@(media|keyframes)[^{]*\{(?:[^{}]*\{[^{}]*\})*[^{}]*\}/g, "");
  return [...source.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map(([, selectors, body]) => {
    const kept = selectors.trim().split(/,(?![^(]*\))/).map((s) => s.trim()).filter((s) => {
      if (/^(:root|\[data-theme="light"\])$/.test(s)) return true;
      if (/#|@|data-theme|:has|:hover|\bbody\b|\bhtml\b/.test(s)) return false;
      const classes = [...s.replace(/:not\([^)]*\)/g, "").matchAll(/\.([\w-]+)/g)].map(([, c]) => c);
      return classes.length ? classes.every((c) => has.has(c)) : /^(\*|button|svg)$/.test(s);
    }).map((s) => (/^(:root|\[data-theme="light"\])$/.test(s) ? ".screen" : `.screen ${s}`));
    return kept.length ? `${[...new Set(kept)].join(",")}{${body}}` : "";
  }).join("\n");
};
const squeeze = (css) => css.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\s+/g, " ").replace(/ ?([{};,]) ?/g, "$1").trim();
const css = squeeze(`${phoneCss(demo({ you: "", answer: "", calls: [["", "", ""], ["", "", ""], ["", "", ""]] }))}\n${read("site.css")}`);

// ---------- pages ----------
/** Every landing page says what it is and links to the page that holds all the limits. */
const check = (path, html) => {
  if (html.includes('class="demo"') && !html.includes(`</figure>\n  <p class="fine under-demo">${LINE}</p>`)) throw new Error(`${path}: the drawn demo has to say what it is: “${LINE}”`);
  if (html.split("<video").length !== html.split(`</video>\n  <p class="fine under-demo">${MADE} `).length) throw new Error(`${path}: a film has to say how it was made: “${MADE}”`);
  if (html.includes("<video") && !html.includes(asked.film[1])) throw new Error(`${path}: a film, but the question “${asked.film[0]}” says nothing about it`);
  if (path !== "/details/" && !html.includes('href="/details/"')) throw new Error(`${path} has no link to /details/`);
  // The cards of the main page share one line.
  const cards = html.match(/<ul class="everyone">[\s\S]*?<\/ul>/)?.[0] ?? "";
  if (path === "/") for (const [name] of shown) if (!cards.includes(`href="/${name}/"`)) throw new Error(`the main page leaves out /${name}/`);
  if (cards && !html.includes(">All photos made with AI<")) throw new Error(`${path}: the cards need their line “All photos made with AI”`);
  const photos = html.replace(cards, "").split('src="/photos/').length - 1;
  if (photos !== html.split(">Photo made with AI<").length - 1) throw new Error(`${path}: every photo needs its line “Photo made with AI”`);
  if ((photos || cards) && !html.includes("<summary>Are the pictures real?</summary>")) throw new Error(`${path}: photos, but no question “Are the pictures real?”`);
  const dead = hidden.find((name) => html.includes(`href="/${name}/"`));
  if (dead) throw new Error(`${path} links to /${dead}/, which is hidden`);
  const hole = html.match(/undefined|\{\{|\bNaN\b/);
  if (hole) throw new Error(`${path}: “${html.slice(hole.index - 60, hole.index + 40)}”`);
  return html;
};
const write = (path, html) => { const at = new URL(path.replace(/^\//, "").replace(/(^|\/)$/, "$1index.html"), DIST); mkdirSync(new URL(".", at), { recursive: true }); writeFileSync(at, html); };
/** meta: title, description, headline and picture of the link preview. */
const page = (path, meta, body) => write(path, check(path, include("page", { css, path, meta, body })));

told = new Set();
mkdirSync(DIST, { recursive: true });
page("/", pages.index, include("../pages/index"));
for (const name of hidden) rmSync(new URL(`${name}/`, DIST), { recursive: true, force: true }); // from an earlier build
for (const [name, p] of shown) {
  const headline = plain(`${p.h1} ${p.mark}`);
  page(`/${name}/`, { title: `${p.title ?? headline} · ${site.name}`, description: plain(p.lead), headline, picture: name }, include("visitor", { name, p, ai: p.dev ? "your agent" : "ChatGPT" }));
}
page("/details/", { title: `Good to know · ${site.name}`, description: `What you get with ${site.name}, what you need, and how you stay in charge.`, headline: "Good to know", picture: "index" }, include("../pages/details"));
page("/404.html", { title: `Not found · ${site.name}` }, include("../pages/404"));
const shape = (p) => JSON.stringify(p.parts.map((part) => [part.items.length, part.table?.length, !!part.fine]).concat(p.short[1].length));
if (shape(privacy.en) !== shape(privacy.vi)) throw new Error("privacy.mjs: the two languages don't have the same parts");
for (const p of Object.values(privacy)) page(p.path, { title: `${p.title} · ${site.name}`, description: p.description, headline: p.title, picture: "index", lang: p.lang, calm: true }, include("../pages/privacy", { p }));
const missing = Object.keys(notes).filter((key) => !told.has(key));
if (missing.length) throw new Error(`pages/details.html leaves out: ${missing.join(", ")}`);

// The pictures of link previews, 1200 × 630, for og.sh.
rmSync(new URL("og-src/", DIST), { recursive: true, force: true });
if (process.argv.includes("--og")) {
  for (const [name, p] of Object.entries(visitors)) write(`/og-src/${name}.html`, include("og", { css, headline: `${p.h1} <mark>${p.mark}</mark>`, picture: `${name}-after` }));
  write("/og-src/index.html", include("og", { css, headline: pages.index.headline.replace("for Siri.", "<mark>for Siri.</mark>"), picture: "say-it-after" }));
}
for (const dir of ["fonts", "og", "photos", "media"]) rmSync(new URL(dir, DIST), { recursive: true, force: true });
// og/ also without marks: links that were shared before point there.
for (const dir of ["fonts", "og"]) cpSync(here(dir), new URL(dir, DIST), { recursive: true });
for (const [name, path] of used) cpSync(here(path), new URL(name, DIST));
cpSync(here("../design/brand/icon.svg"), new URL("icon.svg", DIST));
cpSync(here("icon-180.png"), new URL("icon-180.png", DIST));
writeFileSync(new URL("robots.txt", DIST), "User-agent: *\nAllow: /\n"); // noindex is in the pages: a crawler has to be let in to see it
writeFileSync(new URL("_headers", DIST), `/*
  Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; img-src 'self' data:; font-src 'self'; media-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
  X-Content-Type-Options: nosniff
  Referrer-Policy: strict-origin-when-cross-origin
${site.launched ? "" : "  X-Robots-Tag: noindex\n"}/fonts/*
  Cache-Control: public, max-age=31536000, immutable
/photos/*
  Cache-Control: public, max-age=604800
/media/*
  Cache-Control: public, max-age=604800
`);
writeFileSync(new URL("_redirects", DIST), hidden.map((name) => `/${name} / 302\n/${name}/ / 302\n`).join(""));
if (absent.size) console.log(`Drawn phones instead of the films that are not in site/media/: ${[...absent].join(", ")}`);
console.log(`site/dist: ${shown.length} pages for visitors, the main page, the details, 404. Styles ${(css.length / 1024).toFixed(0)} KB`);
