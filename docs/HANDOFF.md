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
- `scripts/make-fixture.py .scratch/<nome>` crea una home finta. Nelle build di debug `HYDRANT_TEST_HOME` la fa usare all'app.
- I test dell'interfaccia girano solo su GitHub: prendono il controllo dello schermo. I log sono privati, ma gli errori finiscono nelle annotazioni pubbliche.
