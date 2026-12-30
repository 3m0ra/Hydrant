# Sicurezza

Ogni modifica passa da `SafetyEngine`. Ordine dei controlli:

1. **Percorso** (`SafetyPolicy`): dentro una cartella autorizzata, non di sistema, non protetto. `~/Library` e le cartelle nascoste sono chiuse, tranne un elenco preciso.
2. **App aperta**: una cache non si tocca se la sua app è in esecuzione.
3. **Identità**: volume, inode, tipo, dimensione e data devono coincidere con quelli visti dall'utente. Per le cartelle di cache basta l'identità.
4. **Link simbolici**: la cartella che contiene l'elemento si apre rifiutandoli in ogni punto (`O_NOFOLLOW_ANY`).
5. **Stato**: proprietario, blocco, file solo nel cloud, iCloud.
6. **Contenuto delle cartelle**: rifiuto se c'è qualcosa di protetto, illeggibile, nel cloud o su un altro volume.
7. **Duplicati**: la copia da conservare deve esistere ed essere identica byte per byte in quel momento.

8. **App**: vedi sotto.

Poi l'elemento va nel Cestino e si controlla che sia arrivato proprio quello. Se no, viene rimesso a posto. Il ripristino non sovrascrive mai.

## Applicazioni e residui
Disinstallare apre zone altrimenti chiuse, quindi ogni elemento dichiara uno scopo (`CleanupPurpose`) legato a un solo identificatore:

- **App**: solo un bundle `.app` in Applicazioni, di sistema o personale, o una cartella sotto. L'identificatore si rilegge al momento dello spostamento. Rifiutate le app di Apple, quelle aperte e quelle con un'estensione di sistema.
- **Dati**: solo i posti di `AppDataPlace` e solo con il nome esatto dell'identificatore. Un nome simile si mostra, ma non si rimuove. I Group Containers sono condivisi: mai rimossi.
- **Contenuto**: restano validi tutti i rifiuti (credenziali, database, repository). In più, un contenitore con documenti dell'utente non si tocca. Dentro il bundle si accettano certificati e database, perché li ha messi lo sviluppatore.
- **Ordine**: prima l'app. Se resta, restano anche i suoi dati.
- **Residui**: nessuna app installata, elemento in background attivo o app nota a macOS dello stesso sviluppatore, e nessuna modifica da 30 giorni. Se l'elenco delle app non si legge per intero, la ricerca si ferma.
- **Artefatti dei progetti** (`node_modules`, `.build`…): serve la prova che li ha creati uno strumento, e nessun file del progetto modificato da 30 giorni.

## Limiti noti
- L'API del Cestino accetta un percorso: tra l'ultimo controllo e lo spostamento resta una finestra minima. Il controllo successivo la rileva, non la impedisce.
- Hydrant non sa se un file generico è aperto in un'altra app.
- Nelle cartelle di cache sono ammessi `.git` e database, perché lì sono normali. Le credenziali no, mai.

## Mai
Eliminazione definitiva, script, comandi esterni, privilegi elevati, modifiche alle protezioni di macOS.
