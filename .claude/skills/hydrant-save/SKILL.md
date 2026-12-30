---
name: hydrant-save
description: Verifica, crea un commit di Hydrant e lo pubblica su GitHub.
disable-model-invocation: true
---

1. Esegui `scripts/check.sh`: se fallisce, fermati.
2. Guarda `git status` e il diff: niente dati personali, segreti o file generati.
3. Crea un commit con un messaggio breve in inglese. 
4. Fai push su `origin main`, mai forzato. Se viene rifiutato, fermati e spiega.
