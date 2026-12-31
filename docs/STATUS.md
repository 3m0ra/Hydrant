# Stato

Milestone: redesign Waterline, dopo la 0.9.0. Non pubblicato.

- Tutte le sezioni previste funzionano. Limiti voluti in KNOWN_ISSUES.md.
- Interfaccia ridisegnata in tutte le sezioni, vedi DESIGN_SYSTEM.md. Motore, regole e icona invariati.
- Verificato a schermo il 31 dicembre 2026 su dati sintetici, con la scena vera dell'app: tutte le sezioni in chiaro e scuro, finestra minima, Dettagli, popover della limpidezza, Invio ed Esc nella revisione, CPU.
- Verificato senza finestre: `scripts/check.sh`, `scripts/trial.sh`, scenari della Panoramica disegnati in memoria.
- Da verificare: popover degli oggetti al passaggio del puntatore, navigazione completa da tastiera, vortice durante una pulizia vera.
- `scripts/ui-tests.sh`: aggiornato ai nuovi testi e compilato, mai arrivato in fondo nella CI.
- Non verificato: iCloud e altri cloud reali, backup di dispositivi reali, cartelle Containers di app reali, VoiceOver a orecchio.
- Codice su https://github.com/3m0ra/Hydrant. Release 0.9.0 nella pagina Releases.
