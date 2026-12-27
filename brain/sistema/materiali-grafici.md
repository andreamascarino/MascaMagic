---
type: Sistema
title: "Dove sono tavole e prove grafiche"
description: "Il ramo con icone, tavole e personaggio; da leggere se si rimette mano alla grafica."
tags: [icona, tavole, grafica]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Dove sono tavole e prove grafiche

Le tavole di lavoro stanno sul ramo [`consegna/materiali-grafici`](https://github.com/andreamascarino/MascaMagic/tree/consegna/materiali-grafici), separato dal codice e da non unire:

- `icona/`: tutte le varianti SVG; la scelta finale è `icona/magic/m6c.svg`;
- `ui/`: tavola dell'interfaccia approvata il 15/12/2026 e varianti scartate;
- `cappello/`: stili e umori del personaggio, con gli script che li generano.

Sono bozze: dove differiscono dall'app, vale l'app. Le tavole mostrano ancora il nome MascaScan o «Chiedi al cappello».

I campioni audio delle voci provate non ci sono: le loro licenze non sono state controllate. La voce scelta si ricrea dal passo «Voce inclusa» di `release.yml`.

Le PNG dell'icona nell'app si rigenerano dall'SVG in `docs/icona/` con uno screenshot a sfondo trasparente per ogni misura (fatto con Playwright).
