# Sicurezza

Ogni modifica passa da `SafetyEngine`. Ordine dei controlli:

1. **Percorso** (`SafetyPolicy`): dentro una cartella autorizzata, non di sistema, non protetto. `~/Library` e le cartelle nascoste sono chiuse, tranne un elenco preciso.
2. **App aperta**: una cache non si tocca se la sua app è in esecuzione.
3. **Identità**: volume, inode, tipo, dimensione e data devono coincidere con quelli visti dall'utente. Per le cartelle di cache basta l'identità.
4. **Link simbolici**: la cartella che contiene l'elemento si apre rifiutandoli in ogni punto (`O_NOFOLLOW_ANY`).
5. **Stato**: proprietario, blocco, file solo nel cloud, iCloud.
6. **Contenuto delle cartelle**: rifiuto se c'è qualcosa di protetto, illeggibile, nel cloud o su un altro volume.
7. **Duplicati**: la copia da conservare deve esistere ed essere identica byte per byte in quel momento.

Poi l'elemento va nel Cestino e si controlla che sia arrivato proprio quello. Se no, viene rimesso a posto. Il ripristino non sovrascrive mai.

## Limiti noti
- L'API del Cestino accetta un percorso: tra l'ultimo controllo e lo spostamento resta una finestra minima. Il controllo successivo la rileva, non la impedisce.
- Hydrant non sa se un file generico è aperto in un'altra app.
- Nelle cartelle di cache sono ammessi `.git` e database, perché lì sono normali. Le credenziali no, mai.

## Mai
Eliminazione definitiva, script, comandi esterni, privilegi elevati, modifiche alle protezioni di macOS.
