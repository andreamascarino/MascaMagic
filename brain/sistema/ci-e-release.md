---
type: Sistema
title: "CI, release e stranezze dei runner"
description: "Come si comportano i workflow e come leggere un rosso; da leggere quando la CI fallisce o resta in coda."
tags: [ci, github, release]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# CI, release e stranezze dei runner

Due workflow: `ci.yml` a ogni push (pacchetto su Linux, pacchetto e app su macOS) e `release.yml`, solo a mano, che costruisce il DMG. I passi sono in [verifica](../operativo/verifica.md).

**Trappole incontrate:**
- **Rosso senza errore.** Se GitHub non trova un Mac libero annulla il lavoro dopo circa 15 minuti («not acquired by Runner») e l'esito è «failure». Si rilanciano solo i job falliti. È il caso delle due CI rosse su 605d411 del 22/12/2026, verificato: quella di `main` subito dopo è verde.
- **Coda ferma.** `release.yml` accetta `runner=macos-15-intel`, che di solito parte subito.
- **«Cancelled» dopo due push vicini.** È voluto: `ci.yml` annulla il giro vecchio.
- **Verde falso, corretto.** Fino al 22/12/2026 su `main` una pipe nascondeva l'errore di `xcodebuild`. Ora l'esito è vero; in caso di dubbio cercare «BUILD SUCCEEDED» nel log. Non rimettere `|| true` sulla build.
- **Due architetture insieme.** `swift build` con due `--arch` rifiuta il linguaggio Swift 6: si compila una per volta e si unisce con `lipo`.
- **Versione di Xcode.** L'immagine `macos-26` non aveva Xcode 16.4 (nota del 16/12/2026).
