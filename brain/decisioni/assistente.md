---
type: Decisione
title: "Assistente con Claude dentro l'app"
description: "Perché l'assistente usa Claude via rete e quali limiti ha; da leggere prima di toccare Assistant."
tags: [assistente, claude, sicurezza]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Assistente con Claude dentro l'app

**Quando:** proposta approvata il 16/12/2026; clic sullo schermo approvato il 17/12/2026.

**Decisione:** un personaggio che risponde ai dubbi sul Mac un passo alla volta, usando Claude Opus via API a consumo.

**Perché:**
- per il proprietario contano soprattutto indicazioni giuste e chiare; il modello di Apple sul Mac è stato giudicato meno bravo e limitato ai Mac recenti;
- l'uso previsto è di una sola persona: la spesa è bassa e ha un tetto deciso dal proprietario nella Console;
- per non andare a memoria riceve i fatti del Mac e cerca solo su `support.apple.com`.

**Limiti voluti:** non invia, non cancella e non paga di propria iniziativa; il blocco è nell'app, non solo nel prompt. Domande e schermate escono dal Mac verso Anthropic.

**Rimandato:** bacchetta che indica il punto sullo schermo e riordino di file e cartelle, sempre con anteprima, conferma e annulla (riga 11 della [ROADMAP](../../ROADMAP.md)).

Funzionamento in [CLAUDE.md](../../CLAUDE.md), «Il Cappello (assistente)». Vedi anche [chiave e copia personale](chiave-e-copia-personale.md) e [ordini a voce](ordini-a-voce.md).
