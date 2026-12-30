# Stato

Milestone: M6, release 0.9.0

- Tutte le sezioni previste funzionano. Limiti voluti in KNOWN_ISSUES.md.
- Verificato: test del motore, schermate fuori schermo su dati sintetici, DMG.
- `scripts/trial.sh` completa analisi, pulizia, disinstallazione e ripristino con la logica dell'app, senza finestre e senza sandbox.
- `scripts/ui-tests.sh` dovrebbe provare lo stesso con l'app vera, solo nella CI: non è ancora mai arrivato in fondo.
- Non verificato: iCloud e altri cloud reali, backup di dispositivi reali, cartelle Containers di app reali, VoiceOver a orecchio.
- Codice su https://github.com/3m0ra/Hydrant. Release 0.9.0 nella pagina Releases.
