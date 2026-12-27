---
type: Operativo
title: "Come si fa una prova sul Mac"
description: "Come preparare una prova per il proprietario e che cosa chiedere indietro; da leggere prima di consegnare un DMG."
tags: [prove, dmg, permessi]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Come si fa una prova sul Mac

Le prove su Mac e scanner le fa solo il proprietario.

- Dare **un solo blocco** zsh da incollare, senza righe con `#`, oppure il DMG con i passi esatti.
- Non dare per scontata la cartella Download: due blocchi sono falliti l'11/12/2026 perché il file era altrove. Quelli in `docs/` lo cercano da soli.
- Gli artifact di Actions richiedono l'accesso a GitHub; quelli di una release no.
- Dire che cosa guardare, in tre o quattro punti, e che cosa non è mai stato provato.

**Permessi.** Dopo ogni nuova build Schermo e Accessibilità vanno ridati, anche se l'interruttore sembra acceso ([perché](../debiti/firma-ad-hoc.md)). Per azzerarli:

```
osascript -e 'quit app "MascaMagic"'
tccutil reset ScreenCapture it.mascamagic.MascaMagic
tccutil reset Accessibility it.mascamagic.MascaMagic
open -a MascaMagic
```

Il proprietario li ha usati il 22/12/2026; dopo aver ridato i permessi ha confermato che funzionava.

Guide pronte: [Brother](../../docs/prova-brother.md), [eSCL](../../docs/prova-escl.md), [installazione](../../docs/installazione.md).
