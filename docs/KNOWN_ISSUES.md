# Problemi noti

## `xcodebuild` non parte sul Mac di sviluppo
Mancano componenti di sistema di Xcode. Si risolve con `sudo xcodebuild -runFirstLaunch`. Intanto `scripts/build.sh` compila con `swiftc`. Il progetto Xcode non è quindi ancora stato provato.

## App non notarizzata
La firma è locale. Su altri Mac Gatekeeper chiederà una conferma. La notarizzazione richiede l'Apple Developer Program, a pagamento.

## Cache di Safari non gestita
macOS la protegge. Si svuota da Safari.

## Cloni APFS parziali
Si riconoscono solo i cloni completi. Per file clonati e poi modificati lo spazio recuperabile è una stima per eccesso.
