---
type: Debito
title: "Il DMG finale scade il 22/03/2027"
description: "La 0.2.0-43 esiste solo come artifact; da leggere se il link non funziona più."
tags: [dmg, scadenza, release]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Il DMG finale scade il 22/03/2027

Il DMG `MascaMagic-0.2.0-43` sta in [questa esecuzione](https://github.com/andreamascarino/MascaMagic/actions/runs/51102909502) e GitHub lo cancella il 22/03/2027 (data letta su GitHub il 27/12/2026). Le sessioni in cloud non sono riuscite a scaricarlo, quindi non ne esiste una copia nota oltre a quella eventuale del proprietario.

**Non si perde il lavoro:** si ricostruisce da `main` con `release.yml` ([verifica](../operativo/verifica.md)), ottenendo un numero di build nuovo e quindi permessi da ridare.

La costruzione scarica motore e voce da release pubbliche di sherpa-onnx: se sparissero, il passo «Voce inclusa» fallirebbe. Lo stesso vale se GitHub ritirasse Xcode 16.4 dalle sue macchine.

**Come chiuderlo:** il proprietario conserva una copia del file, oppure chiede una release pubblica dopo la [licenza della voce](licenza-voce.md).
