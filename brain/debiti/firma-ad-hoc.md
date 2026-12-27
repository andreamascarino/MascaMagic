---
type: Debito
title: "Firma ad hoc: permessi da ridare a ogni build"
description: "Perché Schermo e Accessibilità smettono di valere e quali rimedi esistono; da leggere se un permesso sembra acceso ma non va."
tags: [firma, permessi, macos]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Firma ad hoc: permessi da ridare a ogni build

Per macOS ogni build firmata ad hoc è un'app diversa. L'interruttore della versione precedente resta acceso ma non vale più: osservato dal proprietario il 16 e il 22/12/2026.

**Rimedi già nell'app:** azzera la voce vecchia, richiede il permesso, mostra «manca il permesso» quando è vero. La chiave nel Portachiavi non è legata alla firma, per non far chiedere la password a ogni aggiornamento.

**Soluzioni vere:**
- certificato stabile autofirmato: gratuito, richiede due segreti nel repository che può inserire solo il proprietario. Proposto due volte, senza risposta: **non insistere**. Non toglie «Apri comunque»;
- iscrizione al programma sviluppatori Apple: a pagamento, permette anche la notarizzazione. Non scelta.

Finché resta così, ogni nuovo DMG va accompagnato dai passi di [prove dal vero](../operativo/prove-dal-vero.md).
