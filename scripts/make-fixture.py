#!/usr/bin/env python3
"""Creates a synthetic home and applications folder for trials and screenshots.

Usage: scripts/make-fixture.py <new folder>. Everything in it is invented."""
import os, pathlib, plistlib, sys, time

base = pathlib.Path(sys.argv[1])
if base.exists():
    sys.exit(f"{base} already exists")
home, apps = base / "home", base / "Applications"
MB = 1_000_000


def file(relative, size, days=0, root=home):
    path = root / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    seed = relative.encode() + b"\n"
    path.write_bytes((seed * (size // len(seed) + 1))[:size])
    if days:
        stamp = time.time() - days * 86400
        os.utime(path, (stamp, stamp))
    return path


def app(name, identifier, size, intel=True, arm=True, extra=(), folder="", parent=apps):
    bundle = parent / folder / f"{name}.app"
    (bundle / "Contents/MacOS").mkdir(parents=True)
    info = {"CFBundleIdentifier": identifier, "CFBundleExecutable": name, "CFBundleShortVersionString": "2.4", "CFBundleName": name}
    (bundle / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
    kinds = [k for k, on in ((0x0100000C, arm), (0x01000007, intel)) if on]
    header = (0xCAFEBABE).to_bytes(4, "big") + len(kinds).to_bytes(4, "big") + b"".join(k.to_bytes(4, "big") + bytes(16) for k in kinds)
    (bundle / "Contents/MacOS" / name).write_bytes(header + os.urandom(size))
    for item in extra:
        file(f"{folder + '/' if folder else ''}{name}.app/{item}", 10, root=apps)


for i, (name, size) in enumerate([("Holiday.mov", 42), ("Interview.mov", 28), ("Timelapse.mp4", 17)]):
    file(f"Movies/{name}", size * MB, days=100 * i)
file("Movies/Projects/Trailer/final.mov", 21 * MB, 400)
file("Movies/Projects/Trailer/draft.mov", 9 * MB, 420)
for i in range(30):
    file(f"Pictures/Trip/IMG_{i:03}.jpg", 400_000 + i * 20_000, i * 9)
file("Documents/Reports/report.pdf", 6 * MB)
file("Documents/Reports/data.csv", 3 * MB)
file("Downloads/Installer.dmg", 25 * MB, 60)
file("Downloads/archive.zip", 12 * MB, 120)
copy = file("Documents/photo-original.png", 5 * MB)
(home / "Downloads/photo-copy.png").write_bytes(copy.read_bytes())
file("Library/Caches/org.example.player/data.bin", 14 * MB)
file("Library/Caches/pip/http/x.bin", 8 * MB)
file("Library/Logs/old.log", 2 * MB, 90)
file("Library/Developer/Xcode/DerivedData/Sample-abc/build.o", 33 * MB)
file(".cache/huggingface/hub/models--example--tiny/blob.safetensors", 31 * MB)
for name in ("package.json", "package-lock.json", "src/index.js"):
    file(f"Developer/website/{name}", 900, 90)
file("Developer/website/node_modules/library/index.js", 11 * MB, 90)
stamp = time.time() - 90 * 86400
os.utime(home / "Developer/website/node_modules", (stamp, stamp))

app("Player", "org.example.player", 24 * MB)
# In the applications folder of the home, which needs no second permission.
app("Trial Player", "org.trial.player", 3 * MB, parent=home / "Applications")
file("Library/Preferences/org.trial.player.plist", 4_000)
file("Library/Caches/org.trial.player/data.bin", 1 * MB)
app("Sketchpad", "org.example.sketchpad", 13 * MB, intel=False)
app("Old Scanner", "net.sample.scanner", 9 * MB, arm=False, folder="Scanner Suite")
app("Uninstall Scanner", "net.sample.uninstall", 1 * MB, folder="Scanner Suite")
app("Guard", "com.sample.guard", 7 * MB, extra=["Contents/Library/SystemExtensions/guard.systemextension/x"])
file("Library/Preferences/org.example.player.plist", 4_000)
file("Library/Application Support/org.example.player/playlists.json", 1 * MB)
file("Library/Saved Application State/org.example.player.savedState/windows.plist", 9_000)
file("Library/Containers/org.example.player/Data/Documents/My list.txt", 2_000)
file("Library/Application Support/Player/readme.txt", 3_000)
file("Library/Preferences/com.gone.editor.plist", 4_000, 200)
file("Library/Application Support/com.gone.editor/library.dat", 6 * MB, 200)
stamp = time.time() - 200 * 86400
os.utime(home / "Library/Application Support/com.gone.editor", (stamp, stamp))
file("Library/CloudStorage/OneDrive-Personal/Notes/list.txt", 2 * MB)
agents = home / "Library/LaunchAgents"
agents.mkdir(parents=True)
for label, program in (("org.example.player.helper", "/usr/bin/true"), ("com.gone.editor.agent", "/Applications/Gone.app/agent")):
    (agents / f"{label}.plist").write_bytes(plistlib.dumps({"Label": label, "RunAtLoad": True, "ProgramArguments": [program]}))
print(base)
