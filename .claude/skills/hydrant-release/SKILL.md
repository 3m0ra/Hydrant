---
name: hydrant-release
description: Prepara una release di Hydrant.
disable-model-invocation: true
---

1. Esegui `scripts/check.sh` e `scripts/package.sh`.
2. Aggiorna `CHANGELOG.md` e la versione nel progetto e in `scripts/build.sh`.
3. Mostra versione, checksum e note.
4. Tag, push e pubblicazione solo dopo un sì esplicito dell'utente in chat.
