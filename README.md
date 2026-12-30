<img src="Brand/AppIcon/AppIcon-1024.png" width="128" alt="Red fire hydrant, the Hydrant icon">

# Hydrant

A free, open source and private storage cleaner for macOS. Native Swift and SwiftUI, for Apple silicon.

> Early development (0.1.0). There is no release to download yet.

## What it does today

- Shows what takes up space, with a zoomable disk map and a sortable table.
- Suggests caches, old logs, installers and developer, AI and media files you can remove, and explains the consequences.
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
