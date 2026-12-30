#!/usr/bin/env python3
"""Writes licenses/Rust-crates.txt: the licences of all crates that the core brings into the app. Run it after a change of
core/Cargo.lock:

    python3 scripts/rust-licences.py

It stops if a crate has no licence, or one that is not in ALLOWED.
"""
import json, pathlib, re, subprocess, sys

IOS = pathlib.Path(__file__).resolve().parent.parent
ALLOWED = {"MIT", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "ISC", "Zlib", "0BSD", "Unlicense", "Unicode-3.0", "CDLA-Permissive-2.0", "IJG"}
TARGET = "aarch64-apple-ios"
OWN = {"phonecore"}


def cargo(*args):
    return subprocess.run(["cargo", *args, "--locked", "--manifest-path", IOS / "core/Cargo.toml"], check=True, capture_output=True, text=True).stdout


def is_allowed(licence):
    """`A OR B` needs one of them, `A AND B` both."""
    words = re.findall(r"[\w.+-]+|[()]", licence.replace("/", " OR "))
    return eval(" ".join({"OR": "or", "AND": "and"}.get(w, w if w in "()" else str(w in ALLOWED)) for w in words))


# Only what is linked: no build scripts, no macros, nothing for other systems.
tree = cargo("tree", "-e", "normal,no-proc-macro", "--target", TARGET, "--prefix", "none", "-f", "{p}")
linked = {tuple(line.split()[:2]) for line in tree.splitlines() if line.strip()}
crates = [p for p in json.loads(cargo("metadata", "--format-version", "1"))["packages"] if (p["name"], "v" + p["version"]) in linked and p["name"] not in OWN]
bad = [p["name"] for p in crates if not p["license"] or not is_allowed(p["license"])]
if bad or len(crates) < len(linked) - len(OWN):
    sys.exit(f"Look at these first: {bad or 'not all crates were found'}")

texts, without = {}, []
for crate in sorted(crates, key=lambda p: (p["name"], p["version"])):
    name, folder = f"{crate['name']} {crate['version']}", pathlib.Path(crate["manifest_path"]).parent
    files = sorted(f for f in folder.rglob("*") if f.is_file() and re.match(r"(?i)(licen[sc]e|copying|copyright|notice|unlicense)", f.name))
    for file in files:
        text = "\n".join(line.rstrip() for line in file.read_text(errors="replace").strip().splitlines())
        texts.setdefault(re.sub(r"\s+", " ", text), (text, []))[1].append(name)
    if not files:
        without.append(f"{name}, by {', '.join(re.sub(r' *<.*?>', '', a) for a in crate['authors']) or 'its contributors'}. {crate['license']}. {crate['repository'] or ''}".strip())

rule = "\n\n" + "-" * 40 + "\n\n"
parts = ["The core of this app is linked with these Rust crates:\n\n" + "\n".join(f"{p['name']} {p['version']}: {p['license']}" for p in sorted(crates, key=lambda p: (p["name"], p["version"]))),
         "This software is based in part on the work of the Independent JPEG Group."]
if without:
    parts.append("These come without a licence file. The texts of MIT and Apache-2.0 stand below with other crates.\n\n" + "\n".join(without))
for text, names in sorted(texts.values(), key=lambda t: t[1]):
    parts.append(f"{', '.join(dict.fromkeys(names))}\n\n{text}")
(IOS / "licenses/Rust-crates.txt").write_text(rule.join(parts) + "\n")
print(f"{len(crates)} crates, {len(texts)} texts, {len(without)} without a file: {[w.split(',')[0] for w in without]}")
