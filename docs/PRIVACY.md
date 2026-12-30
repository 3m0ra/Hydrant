# Privacy

- **Rete**: nessun entitlement di rete, quindi macOS blocca ogni connessione. `scripts/lint.sh` rifiuta il codice di rete.
- **Accesso**: solo le cartelle scelte nel pannello di sistema. Accesso completo al disco non richiesto.
- **Contenuti**: l'analisi legge nomi, dimensioni e date. Solo la ricerca di duplicati legge i contenuti, dopo una scelta esplicita. Gli hash restano in memoria.
- **Cartelle mai aperte**: portachiavi, Mail, Messaggi, Safari, Note, chiavi SSH e altre in `SafetyPolicy.privateFolders`.
- **Cosa resta sul Mac**: preferenze, permessi sulle cartelle, cronologia delle pulizie con i percorsi. La cronologia si cancella dalle Impostazioni.
- **Modalità privata**: cronologia e cartelle non vengono salvate. Restano le preferenze, comprese le cartelle escluse.
