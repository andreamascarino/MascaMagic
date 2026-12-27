---
type: Decisione
title: "Tre motori di scansione, scritti da noi"
description: "Perché eSCL, Brother e ImageCaptureCore dietro una sola interfaccia; da leggere prima di toccare i motori."
tags: [scanner, motori, stack]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Tre motori di scansione, scritti da noi

**Quando:** 11/12/2026, nel brief dello Sprint 0. ImageCaptureCore è stato anticipato dallo Sprint 3 allo Sprint 2 lo stesso giorno.

**Decisione:** un solo elenco di scanner e tre motori, in ordine eSCL, Brother nativo, ImageCaptureCore. Nessuna libreria esterna collegata all'app.

**Perché:**
- l'app deve funzionare appena installata, senza driver né configurazione;
- Brother non pubblica più driver macOS per la MFC-9140CDN, che non annuncia eSCL: serve il suo protocollo di rete;
- la HP non si poteva provare prima dell'installazione: se un collegamento fallisce prima della prima pagina, l'app passa da sola al successivo;
- il client HTTP è nostro, non URLSession, per reggere le stranezze degli scanner e provarle con un server finto.

Il protocollo Brother viene da due progetti MIT, citati in [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md). Dettagli in [CLAUDE.md](../../CLAUDE.md), «Stack» ed «eSCL: scelte da ricordare».
