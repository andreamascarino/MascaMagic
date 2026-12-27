---
type: Debito
title: "HP Envy e Apple Silicon mai provati"
description: "Che cosa è solo ipotesi sulla HP e come scoprirlo in un giro; da leggere quando lo scanner è disponibile."
tags: [hp, escl, apple silicon]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# HP Envy e Apple Silicon mai provati

**Stato al 27/12/2026:** nessun esito noto. Il motore eSCL è verificato solo con un server finto; ImageCaptureCore è solo compilato; l'app non risulta provata su un Mac Apple Silicon, anche se i binari sono universali (verificato nel log della build 43).

**Ipotesi da confermare:**
- l'ordine degli elementi di `ScanSettings` accettato dal firmware (c'è una seconda richiesta minima dopo un rifiuto);
- misure reali del piano e tempi ad alta risoluzione;
- fine dei fogli e inceppamento dall'alimentatore;
- ripiego automatico su ImageCaptureCore.

**Come chiuderlo:** una scansione dal vetro e una dall'alimentatore nell'app. Se falliscono, il blocco di [docs/prova-escl.md](../../docs/prova-escl.md) raccoglie tutto in un giro. Annotare poi i fatti in CLAUDE.md accanto a quelli della Brother.

Contesto in [scanner](../sistema/scanner.md).
