---
type: Debito
title: "Codici d'errore Brother non confermati"
description: "Quali errori della Brother sono una mappatura provvisoria; da leggere per lo Sprint 3."
tags: [brother, errori, protocollo]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Codici d'errore Brother non confermati

In `BrotherProtocol.swift` sono supposizioni, mai viste dal vero:

- `0xC2` alimentatore vuoto, `0xC3` inceppamento, `0xC4` coperchio aperto;
- saluto che inizia con `-NG` quando lo scanner è occupato.

Un codice sconosciuto diventa un errore di protocollo, quindi il rischio è un messaggio poco chiaro, non una pagina persa.

**Come chiuderlo:** con la modalità diagnostica attiva, provocare un coperchio aperto, un alimentatore vuoto e uno scanner occupato, poi leggere i codici nel registro. L'inceppamento va colto quando capita. Rientra nello Sprint 3 della [ROADMAP](../../ROADMAP.md).
