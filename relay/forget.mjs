// What the relay has stored about one phone, and deleting it: for whoever runs the relay, when the owner of the phone asks.
//   node forget.mjs <id>                          shows the entry
//   node forget.mjs <id> --changed <key hash>     deletes it, if the owner has changed the address since that hash was shown
// <id>: the first 10 characters behind /mcp/ of the address (20 of one with 52). Never ask for the whole address: the rest is the key.
//
// How they prove that it is theirs: show the entry, then ask them to tap "Change address" in the app, and after that to delete the app or
// keep it switched off. Only the app that owns the entry can change its key. Show it again: another hash is the proof.
//
// It needs a Cloudflare login that may deploy the relay (`npx wrangler login`, or CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID).
// RELAY: the name of the Worker, if it isn't unhand-relay. LOCAL=1: the one that `npm run dev` runs here.
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { getPlatformProxy } from "wrangler";

const [id, flag, before] = process.argv.slice(2);
if (!/^([a-z0-9]{10}|[a-z0-9]{20})$/.test(id ?? "") || (flag && (flag !== "--changed" || !/^[0-9a-f]{64}$/.test(before ?? "")))) {
  console.error("node forget.mjs <the first 10 characters behind /mcp/> [--changed <the key hash from before>]");
  process.exit(2);
}
const folder = mkdtempSync(join(tmpdir(), "forget-")), configPath = join(folder, "wrangler.json");
writeFileSync(configPath, JSON.stringify({ name: "unhand-forget", compatibility_date: "2026-05-27",
  services: [{ binding: "CARE", service: process.env.RELAY ?? "unhand-relay", entrypoint: "Care", remote: !process.env.LOCAL }] }));
const { env, dispose } = await getPlatformProxy({ configPath, persist: false }), look = async () => JSON.parse(await env.CARE.entry(id));
try {
  const entry = await look();
  console.log(entry ?? "Nothing is stored about it.");
  if (entry && flag) {
    if (entry.key === before) console.log("NOT deleted: the address has not been changed since then, so nobody has shown that it is theirs.");
    else if (await env.CARE.forget(id, entry.key)) console.log("Deleted. Now:", (await look()) ?? "nothing is stored about it.");
    else console.log("NOT deleted: the phone is connected. Ask its owner to delete the app, or to switch it off.");
  }
} finally {
  await dispose();
  rmSync(folder, { recursive: true });
}
