# Problemi noti

## CPU al 100% nella 0.9.0
Con la voce nella barra dei menu spenta, che è l'impostazione iniziale, la 0.9.0 può occupare un core intero anche da ferma. Corretto dopo la 0.9.0: macOS ripete il valore di `isInserted` e riscriverlo ridisegnava la scena senza fine.

## App non notarizzata
La firma è locale. Su altri Mac Gatekeeper chiederà una conferma. La notarizzazione richiede l'Apple Developer Program, a pagamento.

## Cache di Safari non gestita
macOS la protegge. Si svuota da Safari.

## Cloni APFS parziali
Si riconoscono solo i cloni completi. Per file clonati e poi modificati lo spazio recuperabile è una stima per eccesso.

## App di proprietà del sistema
Le app installate con un pacchetto o dall'App Store appartengono a `root`: Hydrant lo segnala e non le sposta. Si rimuovono dal Finder o dal Launchpad.

## Contenitori delle app
macOS può chiedere un permesso o negare l'accesso a `~/Library/Containers`. In quel caso l'elemento risulta rifiutato.

## Snapshot e versioni Homebrew
Servono comandi o permessi che la sandbox non concede.
