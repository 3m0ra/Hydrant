# Decisioni

## 1. App Sandbox attiva
Il sistema garantisce ciò che l'app promette: niente rete, solo le cartelle scelte. Costo: non si possono usare `tmutil`, `docker` o `brew`, né leggere alcune cartelle protette. Se M4 lo richiede, se ne riparla.

## 2. Nessuna dipendenza
Bastano i framework di Apple.

## 3. `fts(3)` per la scansione
API documentata, veloce, non segue i link. Ha evitato la complessità di `getattrlistbulk`.

## 4. Solo Cestino
La prima versione non elimina mai in modo definitivo.

## 5. Licenza MIT
La specifica iniziale la preferisce; un appunto successivo suggerisce GPL-3.0. Pubblicato con MIT; si può cambiare per le versioni future, non per quelle già pubblicate.

## 6. Nome Hydrant
Scelto dall'utente. Una ricerca non ha trovato app Mac di pulizia omonime. Esistono il pacchetto GNU Hydrant e marchi registrati "Hydrant" per bevande. Non è un parere legale.

## 7. Barre in tinta unica
Dieci categorie colorate non sono distinguibili per tutti. Lunghezza ed etichetta bastano.

## 8. macOS 14 come minimo
Serve per Observation e per le API SwiftUI usate.

## 9. Icona A, piatta
Scelta dall'utente il 30 dicembre 2026 tra tre proposte. B e C restano solo come sorgenti.

## 10. Disinstallazione solo per identificatore
Il nome uguale non prova nulla. Si perde qualche residuo, non si perdono file altrui.

## 11. I database dell'app non si rimuovono
Un archivio di note o messaggi è un database: può essere l'unica copia. L'app lo mostra e lascia decidere nel Finder.

## 12. Snapshot, cloud ed elementi login in sola lettura
Le API pubbliche non bastano per intervenire dalla sandbox con garanzie. L'app spiega dove farlo in macOS. `evictUbiquitousItem` per iCloud è rimandata: non si può provare senza dati reali.

## 13. Prima release 0.9.0
La 1.0 aspetta l'uso su Mac reali, che i dati sintetici non sostituiscono.

## 14. Interfaccia Waterline
Specifica dell'utente del 30 dicembre 2026. L'acqua disegnata con `Canvas`, senza dipendenze né shader. Il motore non cambia: la Panoramica legge soltanto.

## 15. Formula della limpidezza
(elementi a basso rischio + residui di app a basso rischio + copie in più dei duplicati indipendenti) ÷ byte analizzati, per contenitore APFS. Gli elementi da valutare, i file grandi e quelli protetti non contano: non sono sporco. Percorsi annidati contati una volta; se due voci coincidono vale la più prudente. Non misura salute, sicurezza o velocità del Mac.

## 16. Simulazioni solo in memoria
Non hanno spostato nulla: la Cronologia le mostra a parte e si perdono alla chiusura.
