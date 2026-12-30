# Test

- `scripts/test.sh`: motore, su cartelle temporanee e con un Cestino simulato.
- `scripts/snapshots.sh`: schermate da guardare, su dati sintetici.
- `scripts/check-strings.py`: ogni testo in inglese e italiano.
- `scripts/trial.sh`: compiti completi con la logica dell'app, senza finestra. Sposta file sintetici nel Cestino e li rimette a posto. Gira senza sandbox.
- `scripts/ui-tests.sh`: usa l'app vera su dati sintetici, solo nella CI. `scripts/ui-tests.sh build` la compila soltanto.

## Benchmark dello scanner

Misurati il 30 dicembre 2026 su Mac con Apple silicon (arm64), macOS 15.3.1, build release, file vuoti appena creati e quindi metadati in cache. Un solo passaggio per riga. Su un disco reale e a freddo i tempi saranno più lunghi.

| File | Tempo | CPU | Picco RAM | Annullamento |
|---|---|---|---|---|
| 10.000 | 0,007 s | 0,008 s | 4,4 MB | < 1 ms |
| 100.000 | 0,089 s | 0,090 s | 18,3 MB | < 1 ms |
| 1.000.000 | 9,2 s | 3,9 s | 115 MB | 3 ms |

Non misurati: reattività dell'interfaccia, letture su disco.
