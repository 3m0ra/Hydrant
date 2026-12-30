---
name: hydrant-security
description: Revisione di sicurezza e privacy di Hydrant.
---

1. Esegui `scripts/lint.sh` e `scripts/test.sh safety`.
2. Confronta il diff con `docs/SAFETY.md` e `docs/PRIVACY.md`.
3. Cerca scenari in cui un file non scelto viene spostato o rivelato.
4. Riporta solo problemi con uno scenario concreto.
