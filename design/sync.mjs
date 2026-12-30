// tokens.json and copy.json are the sources. This checks them, and writes what is made from them:
// the tables in DESIGN.md, mockups/tokens.css and mockups/copy.js.
import { readFileSync, writeFileSync } from "node:fs";

const at = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(at(path), "utf8");
const tokens = JSON.parse(read("tokens.json"));
const copy = JSON.parse(read("copy.json"));

// WCAG 2 contrast
const light = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255)
  .map((v) => (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4))
  .reduce((sum, v, i) => sum + v * [0.2126, 0.7152, 0.0722][i], 0);
const ratio = (a, b) => { const [x, y] = [light(a), light(b)].sort((m, n) => n - m); return (x + 0.05) / (y + 0.05); };

const wrong = [];
const contrast = tokens.contrast.map(([over, under, least]) => {
  const [l, d] = ["light", "dark"].map((mode) => ratio(tokens.color[over][mode], tokens.color[under][mode]));
  if (Math.min(l, d) < least) wrong.push(`${over} on ${under}: ${l.toFixed(2)} / ${d.toFixed(2)}, needs ${least}`);
  return [`\`${over}\` on \`${under}\``, l.toFixed(1), d.toFixed(1), least];
});
const holes = (text) => (text.match(/{\w+}/g) ?? []).sort().join();
const keys = new Set();
for (const { key, en, enOne = en, vi } of copy.flatMap((s) => s.rows)) {
  if (keys.has(key)) wrong.push(`${key} is there twice`);
  if (!en || !vi || holes(en) !== holes(vi) || holes(en) !== holes(enOne)) wrong.push(`${key}: English and Vietnamese don't match`);
  keys.add(key);
}
if (wrong.length) { console.error(wrong.join("\n")); process.exit(1); }

const table = (head, rows) => [head, head.map(() => "---"), ...rows].map((r) => `| ${r.map((c) => String(c ?? "").replaceAll("|", "\\|")).join(" | ")} |`).join("\n");
const tables = {
  colours: table(["Role", "Light", "Dark", "Use"], Object.entries(tokens.color).map(([name, c]) => [`\`${name}\``, c.light, c.dark, c.use])),
  contrast: table(["Pair", "Light", "Dark", "At least"], contrast),
  type: table(["Style", "Font", "Size / line", "Weight", "Tracking", "Use"], Object.entries(tokens.type).map(([name, t]) =>
    [`\`${name}\``, tokens.font[t.font].family, `${t.size} / ${t.line}`, t.weight, t.tracking, t.use])),
  space: table(["Token", "Values"], ["space", "layout", "radius", "stroke"].map((name) =>
    [`\`${name}\``, Object.entries(tokens[name]).map(([k, v]) => `${k} **${v}**`).join(" · ")])),
  motion: table(["Token", "ms", "Curve", "Use"], Object.entries(tokens.motion).map(([name, m]) => [`\`${name}\``, m.ms || "", m.curve.join(", "), m.use])),
  copy: copy.map((s) => `### ${s.title}\n\n${table(["Key", "English", "Vietnamese", "Note"], s.rows.map((r) => [`\`${r.key}\``, r.enOne ? `${r.en}<br>One: ${r.enOne}` : r.en, r.vi, r.note]))}`).join("\n\n"),
};

let text = read("DESIGN.md");
for (const [name, made] of Object.entries(tables)) {
  text = text.replace(new RegExp(`<!-- ${name} -->(\\n[^]*?<!-- /${name} -->)?`), () => `<!-- ${name} -->\n${made}\n<!-- /${name} -->`);
}
writeFileSync(at("DESIGN.md"), text);

const dash = (name) => name.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`);
const colours = (mode) => Object.entries(tokens.color).map(([name, c]) => `  --${dash(name)}: ${c[mode]};`).join("\n");
const rest = [
  ...["space", "radius"].flatMap((group) => Object.entries(tokens[group]).map(([k, v]) => `  --${group}-${k}: ${v}px;`)),
  ...Object.entries(tokens.type).map(([k, t]) => `  --type-${k}: ${t.weight} ${t.size}px/${t.line}px var(--${t.font}); --track-${k}: ${t.tracking}px;`),
  ...Object.entries(tokens.motion).filter(([, m]) => m.ms).map(([k, m]) => `  --motion-${k}: ${m.ms}ms cubic-bezier(${m.curve});`),
];
writeFileSync(at("mockups/tokens.css"), `/* Made by design/sync.mjs from design/tokens.json. Don't edit. */
:root {
  color-scheme: light dark;
  --sans: "Geist", system-ui, sans-serif;
  --mono: "Geist Mono", ui-monospace, monospace;
${rest.join("\n")}
}
:root, [data-theme="light"] {
${colours("light")}
}
@media (prefers-color-scheme: dark) {
  :root:not([data-theme]) {
${colours("dark").replace(/^/gm, "  ")}
  }
}
[data-theme="dark"] {
${colours("dark")}
}
`);
writeFileSync(at("mockups/copy.js"), `// Made by design/sync.mjs from design/copy.json. Don't edit.\nconst COPY = ${JSON.stringify(Object.fromEntries(copy.flatMap((s) => s.rows).map((r) => [r.key, [r.en, r.vi, r.enOne]])), null, 1)};\n`);
console.log(`${contrast.length} colour pairs and ${keys.size} strings are right`);
