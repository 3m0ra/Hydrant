# Design system: Waterline

Codice in `Hydrant/DesignSystem/` (colori, misure, pulsanti, vocabolario), `Hydrant/Components/` e `Hydrant/Waterline/`.

## La Panoramica
Tre informazioni, indipendenti tra loro:
- **Livello**: quota di disco davvero occupata, chiesta a macOS. Capacità ignota: niente acqua e nessuno 0%.
- **Limpidezza**: residui riconosciuti ÷ byte analizzati sullo stesso disco. Sotto 1% cristallina, 3% buona, 7% da ottimizzare, 15% da pulire, oltre molti residui. Senza analisi l'acqua è neutra.
- **Oggetti**: le categorie trovate davvero. Posizione fissa a parità di dati, mai su testi o pulsanti. Un clic apre la sezione, non rimuove nulla.

La linea tratteggiata è sempre indicata come stima dopo lo svuotamento del Cestino.

## Regole
- **Colori**: solo da `Palette`, con valori chiaro, scuro e contrasto elevato. Il rosso resta nell'icona. Testo ad almeno 4,5:1, verificato dai test.
- **Rischio e limpidezza**: sempre anche a parole, mai solo colore.
- **Spazi**: griglia da 4 pt (`Spacing`). **Caratteri**: di sistema, le dimensioni diventano font solo in `Metrics.swift`.
- **Pulsanti**: uno principale per schermata, `.hydrantPrimary`. Nelle conferme Invio annulla, non rimuove.
- **Riquadri**: ogni contenuto di split view o pannello usa `.fillsPane()`, altrimenti i testi misurati a larghezza zero lo fanno crescere oltre la finestra.
- **Movimento**: con `WaterTicker`, non `TimelineView`. 15 fotogrammi al secondo a riposo, 30 al lavoro. Fermo con Riduci movimento, risparmio energetico, finestra coperta o app non in primo piano.
- **Grafici**: tinta unica con etichette dirette. La mappa ha sempre accanto la tabella equivalente.
- **Avanzamento**: percentuale solo se il totale è noto.
- **Testi**: brevi, concreti, senza allarmi. Dire cosa succede e come si torna indietro.
