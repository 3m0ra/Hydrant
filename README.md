<img src="Brand/AppIcon/AppIcon-1024.png" width="128" alt="Red fire hydrant, the Hydrant icon">

# Hydrant

A free, open source and private storage cleaner for macOS. Native Swift and SwiftUI, for Apple silicon.

> Version 0.9.0. The engine and complete cleanup tasks are tested on synthetic files. The automated test of the windows has not completed yet, and the app has not been proven on many Macs.

## Install

1. Download `Hydrant-0.9.0.dmg` from [Releases](https://github.com/3m0ra/Hydrant/releases). It needs an Apple silicon Mac with macOS 14 or later.
2. Open it and drag Hydrant to Applications.
3. The first time, macOS says that it cannot verify the developer, because the app is not notarized. Open System Settings › Privacy & Security and choose Open Anyway. If you prefer, build it from source instead.

## What it does today

- Shows what takes up space, as a map, rings, a folder tree or a sortable table.
- Suggests caches, old logs, installers and developer, AI and media files you can remove, and explains the consequences.
- Uninstalls apps together with the files that certainly belong to them, and finds leftovers of removed apps.
- Shows disks, device backups, cloud folders and login items, for information only.
- Finds large files and exact duplicates. One copy always stays.
- Moves items to the Trash after a review, and can put them back.

## What it never does

- **No network.** The app runs in the App Sandbox without network permission, so macOS blocks any connection.
- **No telemetry, accounts, ads or paid features.**
- **No access you did not give.** It only sees the folders you choose.
- **No permanent deletion.** Items go to the Trash, and Hydrant does not claim space is free until it is.

## Build

Needs macOS 14 or later and Xcode 16.

```bash
scripts/build.sh release
```

The app is in `build/Hydrant.app`. `scripts/check.sh` runs lint, tests, build and string checks.

## Documentation

[Safety](docs/SAFETY.md) · [Privacy](docs/PRIVACY.md) · [Architecture](docs/ARCHITECTURE.md) · [Roadmap](docs/ROADMAP.md) · [Contributing](CONTRIBUTING.md)

The documents in `docs/` are in Italian. The app is in English and Italian.

## License

[MIT](LICENSE). Hydrant has no third-party dependencies.
