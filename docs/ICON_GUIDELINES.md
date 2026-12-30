# Icona

- Area 1024×1024, riquadro 824×824 con raggio 185, avorio `#F5F3EE` uniforme.
- Idrante al centro: cupola, dado, due bocchettoni laterali, uno frontale, bulloni, base larga.
- Leggibile a 16 pixel. Niente testo, acqua, fiamme o volti.

## Icona adottata: A
Piatta, quattro toni di rosso più i bulloni in Steel Gray. Nessuna sfumatura né ombra. La metà destra è in ombra piena.
La stessa versione vale per chiaro e scuro: il riquadro avorio si stacca su entrambi (`Brand/Previews/app-icon.png`).

## Proposte non adottate
- **B** tridimensionale, luce da sinistra.
- **C** vintage, scanalata, con tappi in acciaio e catena.

Si modificano in `Brand/Sources/generate.py` e si esportano con `scripts/export-icons.sh`. Lo script aggiorna anche il catalogo di Xcode e `AppIcon.icns`: non modificare a mano i PNG.
