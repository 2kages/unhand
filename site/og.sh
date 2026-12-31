#!/bin/sh
# Makes the 1200×630 pictures for link previews, site/og/*.jpg, with Ego Browser. Run it after a headline or a photo changed.
set -e
cd "$(dirname "$0")"
node build.mjs --og
python3 -m http.server 8934 --bind 127.0.0.1 -d dist >/dev/null 2>&1 & server=$!
trap 'kill $server' EXIT
sleep 1
mkdir -p og
ego-browser nodejs <<JS
const task = await createTaskSpace("link previews"), page = task.page("p1"), fs = await import("node:fs/promises");
await page.cdp("Emulation.setFocusEmulationEnabled", { enabled: true });
await page.cdp("Emulation.setDeviceMetricsOverride", { width: 1200, height: 630, deviceScaleFactor: 1, mobile: true });
for (const name of (await fs.readdir("$PWD/dist/og-src")).map((file) => file.replace(".html", ""))) {
  await page.goto("http://127.0.0.1:8934/og-src/" + name + ".html");
  await page.evaluate(async () => { await document.fonts.ready; await Promise.all([...document.images].map((image) => image.decode())); });
  const { data } = await page.cdp("Page.captureScreenshot", { format: "png", clip: { x: 0, y: 0, width: 1200, height: 630, scale: 1 } });
  await fs.writeFile("$PWD/og/" + name + ".png", Buffer.from(data, "base64"));
}
await task.finish({ keep: [] });
JS
for picture in og/*.png; do magick "$picture" -strip -quality 84 "${picture%.png}.jpg" && rm "$picture"; done
node build.mjs
