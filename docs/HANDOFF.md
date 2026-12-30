# Passaggio di consegne

Leggi prima STATUS.md.

## Decisioni in attesa dell'utente
- Licenza: pubblicato con MIT. GPL-3.0 resta possibile per le versioni future.
- Fine della specifica, interrotta alla sezione 28.

## Da sapere
- I commit usano l'email noreply di GitHub, impostata solo in questo repository.
- `scripts/build.sh` usa Xcode. Se `xcodebuild` non parte compila con `swiftc`; in quel caso serve `sudo xcodebuild -runFirstLaunch`.
- In sandbox la home reale è `PathTools.realHome`, non `NSHomeDirectory()`.
- I test stanno in `/private/var`, che la policy vieta: usano `systemExceptions`, interno al modulo.
- Le cartelle sintetiche per le prove a mano vanno in `.scratch/`, ignorata da Git.
