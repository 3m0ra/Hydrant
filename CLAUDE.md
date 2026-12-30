# Hydrant

Pulitore per macOS: gratuito, open source, tutto in locale. Swift 6, SwiftUI, macOS 14+. Nome definitivo.

## A inizio sessione
Leggi solo `docs/STATUS.md` e `docs/HANDOFF.md`, poi `scripts/project-status.sh`. Il resto di `docs/` solo se serve.

## Comandi
- `scripts/check.sh`: lint, test, build, stringhe. Obbligatorio prima di un commit.
- `scripts/test.sh [safety]`, `scripts/build.sh [debug|release]`, `scripts/lint.sh`
- `scripts/trial.sh`: prova completa con file finti, senza finestra. `scripts/ui-tests.sh`: solo CI
- `scripts/snapshots.sh <cartella sintetica>`: schermate fuori schermo in `build/snapshots`
- `scripts/benchmark.sh`, `scripts/export-icons.sh`, `scripts/package.sh`

## Mappa
- `Packages/HydrantCore`: motore senza interfaccia, con i test
- `Hydrant/`: app SwiftUI. `App/AppModel.swift` è lo stato condiviso
- `Brand/`: sorgenti grafici

## Regole non negoziabili
1. Solo `SafetyEngine.swift` modifica file dell'utente. Nessun modulo lo aggira.
2. Mai rete, processi esterni, telemetria, helper privilegiati o nuovi entitlement.
3. Nel dubbio non si elimina: una regola nuova richiede fonte, conseguenza e test.
4. Mai dire che lo spazio è liberato se i file sono nel Cestino. Mai numeri o benchmark inventati.
5. Sviluppo e test solo con dati sintetici. Mai scansionare la home reale.
6. Nel repository niente percorsi, nomi, email, log o schermate reali.
7. Nessuna schermata o pulsante finto: una sezione entra nella sidebar quando funziona.
8. Commit e push su `origin/main` (3m0ra/Hydrant) sono autorizzati dall'utente, sempre dopo `scripts/check.sh`. Push forzati, release e impostazioni del repository richiedono un ok ogni volta.

## Convenzioni
- Codice e commenti in inglese, documenti in italiano. Con l'utente si parla italiano, in breve.
- Testi dell'app in inglese nel codice, italiano in `Localizable.xcstrings`; regole e rifiuti in `Rules.xcstrings`.
- Nessuna dipendenza esterna senza una decisione in `docs/DECISIONS.md`.
- Report finale: MILESTONE, ATTIVITÀ, STATO, MODIFICHE, TEST, PROBLEMI, GITHUB, PROSSIMO PASSO.
