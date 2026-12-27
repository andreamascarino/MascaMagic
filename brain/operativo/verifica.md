---
type: Operativo
title: "Verificare e fare una versione"
description: "Comando per Linux, che cosa richiede un Mac e passi per il DMG; da leggere prima di dichiarare finito un lavoro."
tags: [test, linux, mac, release]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Verificare e fare una versione

## Su Linux: il pacchetto
Dalla radice del repository, con Docker attivo:

```
docker run --rm -v "$PWD/Packages/MascaMagicCore:/pkg:ro" swift:6.1 bash -c 'cp -r /pkg /w && cd /w && swift test --build-path /tmp/b'
```

Eseguito il 27/12/2026 su a3291a5: 316 test passati in circa un minuto. Con Swift già installato basta `swift test --package-path Packages/MascaMagicCore`.

## Solo su un Mac con Xcode 16.4
- Compilare l'app: `xcodegen generate`, poi il comando di build in [CLAUDE.md](../../CLAUDE.md), «Comandi».
- I test che usano i framework Apple: su macOS sono 333, contro i 316 di Linux.
- Firma, DMG, controllo dei binari universali.

Senza un Mac fa tutto GitHub Actions a ogni push. La CI garantisce che l'app compili, non che funzioni: schermate, voce, permessi e scanner si vedono solo su un Mac vero.

## Fare una versione
1. Alzare `CFBundleShortVersionString` in `project.yml` e aggiornare [docs/novita.md](../../docs/novita.md). Il numero di build sale da solo.
2. Unire su `main` con il sì del proprietario e aspettare la CI verde.
3. Costruire il DMG, che resta un artifact per 90 giorni:

```
gh api -X POST repos/andreamascarino/MascaMagic/actions/workflows/release.yml/dispatches -f ref=main
```

4. Il workflow stesso controlla che app, voce e diagnostica siano arm64 e x86_64. Se la coda è ferma aggiungere `-f 'inputs[runner]=macos-15-intel'`.
5. Far provare il DMG al proprietario.
6. **Solo se il proprietario chiede una release pubblica**, e dopo aver chiuso la [licenza della voce](../debiti/licenza-voce.md), aggiungere al comando del punto 3 `-f 'inputs[tag]=vX.Y.Z'`. Con `-f 'inputs[da_esecuzione]=ID'` si riusa un DMG già costruito.
