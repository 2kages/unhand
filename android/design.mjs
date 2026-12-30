// Writes what the app takes from ../design: its strings, colours, icon and wordmark. After a change there: node design.mjs
import { readFileSync, readdirSync, writeFileSync } from "node:fs";

const here = (path) => new URL(path, import.meta.url);
const read = (path) => readFileSync(here(path), "utf8");
const RES = "app/src/main/res", NOTE = "Made by design.mjs from ../design. Change it there.";
const write = (path, text) => { writeFileSync(here(path), text); console.log(path); };
const xml = (path, body) => write(`${RES}/${path}`, `<?xml version="1.0" encoding="utf-8"?>\n<!-- ${NOTE} -->\n${body}\n`);

// Strings: only those the app uses. "home.node.ai" is R.string.home_node_ai, and {braces} are filled in in the order of the English text.
const sources = ["app/src/main/kotlin/com/twokages/phoneconnector/", "app/src/main/kotlin/com/twokages/phoneconnector/ui/"]
  .flatMap((folder) => readdirSync(here(folder)).filter((f) => f.endsWith(".kt")).map((f) => read(folder + f)));
sources.push(read("app/src/main/AndroidManifest.xml"), read(`${RES}/xml/accessibility.xml`), read(`${RES}/xml/shortcuts.xml`));
const used = new Set(sources.flatMap((text) => [...text.matchAll(/(?:R\.|@)(?:string|plurals)[./](\w+)/g)].map((m) => m[1])));
const rows = JSON.parse(read("../design/copy.json")).flatMap((group) => group.rows ?? []);
const name = (key) => key.replaceAll(".", "_");
const text = (words, row) => {
  const names = [...new Set([...row.en.matchAll(/\{(\w+)\}/g)].map((m) => m[1]))];
  return words.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replace(/['"]/g, "\\$&").replaceAll("%", names.length ? "%%" : "%")
    .replace(/\{(\w+)\}/g, (_, n) => `%${names.indexOf(n) + 1}$s`);
};
const strings = (language) => rows.filter(({ key }) => used.has(name(key))).map((row) => {
  if (language === "vi") used.delete(name(row.key));
  if (!row.enOne) return `    <string name="${name(row.key)}">${text(row[language], row)}</string>`;
  const forms = language === "en" ? [["one", row.enOne], ["other", row.en]] : [["other", row.vi]]; // Vietnamese has one form
  return `    <plurals name="${name(row.key)}">\n${forms.map(([quantity, form]) => `        <item quantity="${quantity}">${text(form, row)}</item>`).join("\n")}\n    </plurals>`;
});
for (const [folder, language] of [["values", "en"], ["values-vi", "vi"]]) xml(`${folder}/strings.xml`, `<resources>\n${strings(language).join("\n")}\n</resources>`);
if (used.size) throw new Error(`Not in copy.json: ${[...used].join(", ")}`);

const { color } = JSON.parse(read("../design/tokens.json"));
const hex = (c) => c.length === 9 ? c.slice(7) + c.slice(1, 7) : `FF${c.slice(1)}`; // Android puts the opacity first
for (const [folder, look] of [["values", "light"], ["values-night", "dark"]]) {
  xml(`${folder}/colors.xml`, `<resources>\n${["page", "ink"].map((c) => `    <color name="${c}">#${hex(color[c][look])}</color>`).join("\n")}\n</resources>`);
}
const palette = (name, look) => `val ${name} = Colors(\n${Object.entries(color).map(([c, v]) => `    ${c} = Color(0x${hex(v[look])}),`).join("\n")}\n)\n`;
write("app/src/main/kotlin/com/twokages/phoneconnector/ui/Colors.kt", `// ${NOTE}
package com.twokages.phoneconnector.ui

import androidx.compose.ui.graphics.Color

/** What each is for: \`design/DESIGN.md\`, section 3. */
class Colors(
${Object.keys(color).map((c) => `    val ${c}: Color,`).join("\n")}
)

${palette("LIGHT", "light")}
${palette("DARK", "dark")}`);

// Drawings: a group with a stroke and a dot, and letters after it.
function vector(svg, width, height, paint = (c) => c) {
  const [, x, y, w, h] = /viewBox="(\S+) (\S+) (\S+) (\S+)"/.exec(svg);
  const attributes = (text) => Object.fromEntries([...text.matchAll(/([\w-]+)="([^"]*)"/g)].map((m) => [m[1], m[2]]));
  const path = (tag) => {
    const a = attributes(tag);
    const data = a.d ?? `M${a.cx - a.r},${a.cy}a${a.r},${a.r} 0 1,0 ${2 * a.r},0a${a.r},${a.r} 0 1,0 ${-2 * a.r},0`;
    const look = a.stroke
      ? `android:strokeColor="${paint(a.stroke)}" android:strokeWidth="${a["stroke-width"]}" android:strokeLineCap="round"`
      : `android:fillColor="${paint(a.fill)}"`;
    return `<path android:pathData="${data}" ${look} />`;
  };
  const body = [...svg.matchAll(/<g transform="translate\((\S+) (\S+)\) scale\((\S+)\)">|<\/g>|<(?:path|circle)[^>]*>/g)].map((m) =>
    m[1] ? `<group android:translateX="${m[1]}" android:translateY="${m[2]}" android:scaleX="${m[3]}" android:scaleY="${m[3]}">` : m[0] === "</g>" ? "</group>" : path(m[0]));
  if (+x || +y) throw new Error("the drawing has to begin at 0 0");
  return `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="${width}dp" android:height="${height}dp" android:viewportWidth="${w}" android:viewportHeight="${h}">\n    ${body.join("\n    ")}\n</vector>`;
}
for (const layer of ["foreground", "monochrome"]) xml(`drawable/icon_${layer}.xml`, vector(read(`../design/brand/android-${layer}.svg`), 108, 108));
xml("drawable/wordmark.xml", vector(read("../design/brand/wordmark-light.svg"), 174, 25, (c) => (c === color.ink.light ? "@color/ink" : c)));
