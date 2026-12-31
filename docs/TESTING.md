# Test

- `scripts/test.sh`: motore, su cartelle temporanee e con un Cestino simulato.
- `scripts/test-interface.sh`: livello, limpidezza, oggetti, previsioni, stati e contrasti. Senza finestre.
- `scripts/render-waterline.sh`: disegna gli scenari della Panoramica in `build/waterline`, senza finestre. I controlli AppKit, come le barre di avanzamento, escono come segnaposto gialli.
- `scripts/snapshots.sh`: schermate da guardare, su dati sintetici. Apre finestre vere: chiedere prima a chi usa il Mac.
- `scripts/check-strings.py`: ogni testo in inglese e italiano.
- `scripts/trial.sh`: compiti completi con la logica dell'app, senza finestra. Sposta file sintetici nel Cestino e li rimette a posto. Gira senza sandbox.
- `scripts/ui-tests.sh`: usa l'app vera su dati sintetici, solo nella CI. `scripts/ui-tests.sh build` la compila soltanto.

## CPU dell'interfaccia

Misurata il 31 dicembre 2026 sullo stesso tipo di Mac, a batteria, codice ottimizzato, finestra 1080×720, 5 secondi per riga, in percentuale di un core.

| Situazione | CPU |
|---|---|
| Panoramica in primo piano, acqua in movimento | circa 8% |
| Altra sezione in primo piano | 0,1% |
| Finestra ridotta a icona o app nascosta | 0,1% |

Con `TimelineView` la stessa acqua costava circa il 23%: per questo c'è `WaterTicker`.

## Benchmark dello scanner

Misurati il 30 dicembre 2026 su Mac con Apple silicon (arm64), macOS 15.3.1, build release, file vuoti appena creati e quindi metadati in cache. Un solo passaggio per riga. Su un disco reale e a freddo i tempi saranno più lunghi.

| File | Tempo | CPU | Picco RAM | Annullamento |
|---|---|---|---|---|
| 10.000 | 0,007 s | 0,008 s | 4,4 MB | < 1 ms |
| 100.000 | 0,089 s | 0,090 s | 18,3 MB | < 1 ms |
| 1.000.000 | 9,2 s | 3,9 s | 115 MB | 3 ms |

Non misurati: energia, reattività dell'interfaccia, letture su disco.
