# Lavorare con Claude Code

**Apertura**: `/hydrant-start`. **Chiusura**: `/hydrant-end`.

**Modelli**: Opus per architettura, sicurezza e revisioni finali. Sonnet per implementazione e test. Haiku per ricerche e documenti semplici. Il modello degli agenti è nel loro file.

**Delega**: di norma nessun agente. Conviene per ricerche estese, per una revisione di sicurezza indipendente o per lavori davvero separati. Massimo tre insieme, mai sugli stessi file, mai due build nella stessa cartella.

**Contesto**: cercare prima di leggere, leggere solo le parti utili, usare il diff. Mai log completi, `build/` o `.build/`.

**Script**: elencati in CLAUDE.md. Danno un esito breve; i dettagli sono in `build/*.txt`.

**Memoria**: STATUS è il presente, HANDOFF ciò che serve a chi riprende, DECISIONS il perché, TODO le priorità.
