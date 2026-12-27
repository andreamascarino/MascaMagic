---
type: Sistema
title: "Mappa del codice"
description: "Dove sta che cosa e da quale file partire; da leggere prima di aprire il codice."
tags: [architettura, pacchetto, app]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Mappa del codice

L'albero completo è in [CLAUDE.md](../../CLAUDE.md), «Struttura». Qui solo i punti d'ingresso, controllati sul codice il 27/12/2026.

- **Pacchetto** `Packages/MascaMagicCore`: logica e test, compila anche su Linux. Contiene anche `mascamagic-diag`, lo strumento da Terminale.
- **App** `App/`: SwiftUI, si compila solo su macOS. Il progetto Xcode nasce da `project.yml` con XcodeGen e non si committa.

| Per lavorare su | Partire da |
|---|---|
| Scelta dello scanner e ripiego | `Discovery/UnifiedDiscovery.swift` |
| Brother | `Brother/BrotherProtocol.swift` |
| eSCL | `ESCL/ESCLScanEngine.swift` |
| Raddrizzamento e pulizia | `Output/PageCleanup.swift` |
| Schermata di scansione | `App/Model/AppModel.swift` |
| Conversioni | `App/Model/DocumentTools.swift`, `ExternalConverters.swift` |
| Assistente | `App/Model/AssistantModel.swift`, `Assistant/AssistantEngine.swift` |
| Ordini immediati a voce | `Assistant/QuickCommand.swift` |

I motori di rete si provano con server finti in memoria (`FakeBrotherServer`, `FakeESCLServer`), quindi senza scanner.
