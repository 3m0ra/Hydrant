#!/usr/bin/env python3
"""Checks that every interface string, rule and refusal has English and Italian text.

Needs a previous `scripts/build.sh`. Usage: scripts/check-strings.py"""
import glob, json, pathlib, re, subprocess, sys

root = pathlib.Path(__file__).resolve().parent.parent
out = root / "build/strings"
out.mkdir(parents=True, exist_ok=True)
for old in out.glob("*.stringsdata"):
    old.unlink()
sh = lambda *a: subprocess.run(a, cwd=root, check=True, capture_output=True, text=True).stdout.strip()
package = "Packages/HydrantCore"
sh("swift", "build", "--package-path", package)
bin_path = sh("swift", "build", "--package-path", package, "--show-bin-path")
sources = [str(p.relative_to(root)) for p in (root / "Hydrant").rglob("*.swift")]
sh("swiftc", "-c", "-swift-version", "6", "-parse-as-library", "-module-name", "Hydrant",
   "-target", "arm64-apple-macos14.0", "-sdk", sh("xcrun", "--show-sdk-path"), "-I", bin_path + "/Modules",
   "-wmo", "-emit-localized-strings", "-emit-localized-strings-path", str(out), "-o", str(out / "Hydrant.o"), *sources)

used = set()
for name in glob.glob(str(out / "*.stringsdata")):
    for entries in json.load(open(name))["tables"].values():
        used |= {e["key"] for e in entries}
core = root / package / "Sources/HydrantCore"
catalog = (core / "StorageAnalyzer/CleanupCatalog.swift").read_text()
ids = set(re.findall(r'\.init\("(\w+)", \.', catalog)) | {b + "Cache" for b in re.findall(r'^\s+\("(\w+)", "[^"]+", "', catalog, re.M)}
ids |= set(re.findall(r'\("(\w+)", "[^",]+"\)', catalog.split("for (id, folder) in")[1]))
policy = (core / "SafetyEngine/SafetyPolicy.swift").read_text()
cases = re.findall(r"\w+", " ".join(re.findall(r"^    case (.+)$", policy.split("enum SafetyDenial")[1].split("}")[0], re.M)))
ids |= set(re.findall(r'\.init\(id: "(\w+)"', (core / "StorageAnalyzer/ProjectArtifacts.swift").read_text()))
kinds = re.findall(r"\w+", re.search(r"enum Kind: String.*?case ([^\n]+)", (core / "Applications/BundleID.swift").read_text(), re.S)[1])
needed = {f"rule.{i}.{f}" for i in ids for f in ("title", "reason", "consequence")} | {f"appData.{k}.consequence" for k in kinds} | \
    {"reason.appData"} | {f"{f}.{k}" for f in ("reason", "consequence") for k in ("manual", "application")} | {f"denial.{c}" for c in cases}

missing = []
for table, keys in (("Localizable", used), ("Rules", needed)):
    strings = json.load(open(root / f"Hydrant/Resources/{table}.xcstrings"))["strings"]
    for key in sorted(keys):
        entry = strings.get(key)
        if entry is None or (entry.get("shouldTranslate", True) and not {"en", "it"} <= entry.get("localizations", {}).keys()):
            missing.append(f"{table}: {key}")
print("\n".join(missing) if missing else f"Strings complete: {len(used)} interface, {len(needed)} rules and refusals")
sys.exit(bool(missing))
