#!/usr/bin/env python3
"""Writes the String Catalogs, the colours, the pictures, the icon and the wordmark of the app from ../design. Run it after a change there:

    python3 scripts/sync-design.py            writes App/Resources and App/Assets.xcassets
    python3 scripts/sync-design.py --unused   also lists the strings that no Swift file uses

Xcode makes a symbol of every key, `home.address.copy` becomes `.homeAddressCopy`, so a string that is missing or takes
other values doesn't compile.
"""
import json, pathlib, re, shutil, sys

IOS = pathlib.Path(__file__).resolve().parent.parent
DESIGN, OUT = IOS.parent / "design", IOS / "App/Resources"

# Of the values in {braces}, those that are whole numbers. All others are text.
NUMBERS = {("common.step", "n"), ("common.step", "total"), ("home.recent.all", "n"), ("history.deleteAll.body", "n"), ("history.calls", "n"), ("history.steps", "n"), ("history.failed", "n")}


def rows():
    """What the iPhone app may say: not the strings for Android."""
    for row in (row for section in json.loads((DESIGN / "copy.json").read_text()) for row in section["rows"]):
        key, note = row["key"], row.get("note", "")
        # "Android: …" says how Android does it. Without the colon it is there only.
        is_android = note.startswith("Android") and not note.startswith("Android:")
        if not (key.startswith(("a.", "shot.a.")) or key.endswith(".android") or key == "ob.needs.ai.title" or is_android):
            yield row


def filled(key, text):
    """`{n} calls` as the catalog wants it: `%(n)lld calls`."""
    return re.sub(r"\{(\w+)\}", lambda m: f"%({m[1]}){'lld' if (key, m[1]) in NUMBERS else '@'}", text)


def unit(text):
    return {"stringUnit": {"state": "translated", "value": text}}


def catalog(strings):
    return {"sourceLanguage": "en", "strings": strings, "version": "1.1"}


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2, separators=(",", " : ")) + "\n")


def texts():
    app = {}
    for row in rows():
        key = row["key"]
        if key.startswith("sys.siri") or key == "sys.localNetwork":
            continue
        entry = {"extractionState": "manual", "localizations": {}}
        if row.get("note"):
            entry["comment"] = row["note"]
        for language in ("en", "vi"):
            text, one = unit(filled(key, row[language])), row.get(f"{language}One")
            # If one language has a plural, all need one: else iOS takes the English text in Vietnamese too.
            has_plural = "enOne" in row or "viOne" in row
            plural = {"other": text} | ({"one": unit(filled(key, one))} if one else {})
            entry["localizations"][language] = {"variations": {"plural": plural}} if has_plural else text
        app[key] = entry
    write(OUT / "Localizable.xcstrings", catalog(app))

    say = {row["key"]: row for row in rows()}
    both = lambda key: {"extractionState": "manual", "localizations": {l: unit(say[key][l]) for l in ("en", "vi")}}
    write(OUT / "InfoPlist.xcstrings", catalog({"NSLocalNetworkUsageDescription": both("sys.localNetwork")}))

    # "AI" is what Siri calls the app, see INAlternativeAppNames in App/Info.plist.
    phrases = {}
    for key in ("sys.siri1", "sys.siri2", "sys.siri3"):
        name = lambda language: say[key][language].replace("AI", "${applicationName}")
        phrases[name("en")] = {"extractionState": "manual", "localizations": {l: unit(name(l)) for l in ("en", "vi")}}
    write(OUT / "AppShortcuts.xcstrings", catalog(phrases))


def colours():
    folder, info = OUT / "Colors.xcassets", {"author": "xcode", "version": 1}
    shutil.rmtree(folder, ignore_errors=True)
    write(folder / "Contents.json", {"info": info})

    def colour(value):
        parts = [int(value[i:i + 2], 16) / 255 for i in range(1, len(value), 2)] + [1.0]
        return {"color": {"color-space": "srgb", "components": dict(zip(("red", "green", "blue", "alpha"), (f"{p:.3f}" for p in parts)))}, "idiom": "universal"}

    roles = json.loads((DESIGN / "tokens.json").read_text())["color"]
    # The app is light until the owner chooses otherwise, and iOS draws the launch screen without asking it.
    write(folder / "launch.colorset/Contents.json", {"colors": [colour(roles["page"]["light"])], "info": info})
    for role, value in roles.items():
        dark = {"appearances": [{"appearance": "luminosity", "value": "dark"}]}
        write(folder / f"{role}.colorset/Contents.json", {"colors": [colour(value["light"]), dark | colour(value["dark"])], "info": info})


def brand():
    icon = IOS / "App/Assets.xcassets/AppIcon.appiconset"
    for old in icon.glob("*.png"):
        old.unlink()
    shutil.copy(DESIGN / "brand/icon-1024.png", icon / "icon.png")
    word, info = IOS / "App/Assets.xcassets/wordmark.imageset", {"author": "xcode", "version": 1}
    word.mkdir(parents=True, exist_ok=True)
    for mode in ("light", "dark"):
        shutil.copy(DESIGN / f"brand/wordmark-{mode}.svg", word)
    dark = {"appearances": [{"appearance": "luminosity", "value": "dark"}]}
    write(word / "Contents.json", {
        "images": [{"filename": "wordmark-light.svg", "idiom": "universal"}, dark | {"filename": "wordmark-dark.svg", "idiom": "universal"}],
        "info": info, "properties": {"preserves-vector-representation": True},
    })


def shots():
    """What the owner will see in Settings and on ChatGPT's page. `rebuilt-*` are stand-ins until somebody takes the real ones."""
    folder = IOS / "shots"
    shutil.rmtree(folder, ignore_errors=True)
    for part in ("ios", "web"):
        shutil.copytree(DESIGN / "mockups/shots" / part, folder / part)


def unused():
    swift = "\n".join(p.read_text() for d in ("App", "Shared") for p in (IOS / d).rglob("*.swift"))
    used = {name.lower() for name in re.findall(r"\.([A-Za-z_]\w*)", swift)}
    for key in json.loads((OUT / "Localizable.xcstrings").read_text())["strings"]:
        if re.sub(r"\W", "", key).lower() not in used:
            print(key)


texts()
colours()
shots()
brand()
if "--unused" in sys.argv:
    unused()
