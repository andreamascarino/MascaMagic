---
type: Progetto
title: "Versioni e pull request"
description: "Quali versioni esistono, che cosa contengono e da quale commit; da leggere prima di pubblicare o di cercare un DMG."
tags: [versioni, release, dmg]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Versioni e pull request

Verificato su GitHub il 27/12/2026.

- **0.1.0**, 15/12/2026: unica release pubblica (`v0.1.0`), con il vecchio nome `MascaScan.dmg`. Non contiene assistente né nuove opzioni di scansione.
- **0.2.0, build 43**, 22/12/2026: versione finale di oggi, costruita da `main` a3291a5 ([esecuzione](https://github.com/andreamascarino/MascaMagic/actions/runs/51102909502)). È solo un artifact di Actions, non una release: vedi [DMG in scadenza](../debiti/dmg-in-scadenza.md).

La build 42, provata dal proprietario il 22/12/2026, ha lo stesso codice dell'app della 43: dopo sono cambiati solo i documenti e un controllo in `release.yml`.

Pull request, tutte unite:

- 1 e 2: interfaccia e motore Brother (Sprint 1)
- 3: prima icona; 4: «Salva e invia»
- 5: eSCL, scoperta unificata, ripiego (Sprint 2)
- 6: interfaccia a tasti grandi; 7: release pubblica e guida
- 8: nuovo nome e nuova icona
- 9: altri formati in Converti; 10: assistente; 11: opzioni di scansione

Le novità per l'utente stanno in [docs/novita.md](../../docs/novita.md).
