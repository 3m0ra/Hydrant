# Passaggio di consegne

Leggi prima STATUS.md.

## Decisioni in attesa dell'utente
- Icona: A, B o C (`Brand/Previews/variants.png`).
- Licenza: MIT o GPL-3.0, prima di pubblicare.
- GitHub: account, visibilità, identità dei commit. I commit locali usano un autore generico per non esporre l'email.
- Fine della specifica, interrotta alla sezione 28.

## Da sapere
- `scripts/build.sh` ha un percorso alternativo senza `xcodebuild`. Quando Xcode funziona, verifica anche quello principale.
- In sandbox la home reale è `PathTools.realHome`, non `NSHomeDirectory()`.
- I test stanno in `/private/var`, che la policy vieta: usano `systemExceptions`, interno al modulo.
- Le cartelle sintetiche per le prove a mano vanno in `.scratch/`, ignorata da Git.
