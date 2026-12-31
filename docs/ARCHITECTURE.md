# Architettura

```
Hydrant (SwiftUI)  →  AppModel  →  HydrantCore
                                    ├ FileSystem       fts, lstat, snapshot
                                    ├ Scanner          ScanTree, pausa, annullamento
                                    ├ StorageAnalyzer  categorie, regole, treemap
                                    ├ Applications     app, dati collegati, residui, elementi login
                                    ├ DuplicateEngine  confronto esatto, cloni APFS
                                    ├ CleanupEngine    piano, report, ripristino
                                    ├ SafetyEngine     unico accesso in scrittura
                                    └ Persistence      cronologia JSON
```

- `HydrantCore` non conosce l'interfaccia. `SafetyEngine` è interno al modulo: l'app può solo consegnare un `CleanupPlan`.
- `Waterline/Residue.swift` ricava la limpidezza dai risultati del motore, senza toccare il disco. `Features/Overview/OverviewState.swift` riduce `AppModel` a valori semplici, così gli scenari si provano senza finestre.
- `ScanTree` usa array piatti, circa 48 byte per elemento più il nome.
- Il lavoro su disco gira su una coda `utility`, fuori dal main actor.
- Le regole di `CleanupCatalog` descrivono dove guardare. Se una regola sbaglia, `SafetyPolicy` la blocca comunque; un test verifica che siano coerenti.

La cartella `Hydrant/` è sincronizzata con Xcode: i nuovi file entrano da soli nel target.
