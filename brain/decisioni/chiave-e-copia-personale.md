---
type: Decisione
title: "Chiave nel Portachiavi e copia personale"
description: "Dove vive la chiave dell'API e come si porta l'app su un altro Mac; da leggere prima di toccare attivazione o DMG."
tags: [chiave, sicurezza, installazione]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Chiave nel Portachiavi e copia personale

**Quando:** 16/12/2026.

**Decisione:** la chiave si inserisce una volta e resta nel Portachiavi. Per un altro Mac, il menu Assistente → «Prepara una copia per un altro Mac…» crea in locale un DMG con la chiave dentro.

**Perché:** repository e DMG sono pubblici, quindi la chiave non può starci. Il proprietario non vuole reinserirla sull'altro Mac né usare il Terminale. Una copia portata con una chiavetta USB non prende la quarantena, quindi dovrebbe aprirsi con un doppio clic.

**Scartati:**
- chiave nel blocco del Terminale: troppo macchinoso;
- segreto di GitHub: gli artifact di un repository pubblico sono scaricabili;
- servizio in rete che tiene la chiave: un pezzo in più da mantenere.

**Regola:** la copia personale non si pubblica, non passa da GitHub e non si spedisce. Chi la possiede può estrarre la chiave; il tetto di spesa limita il danno. Se finisce in giro, la chiave va revocata nella Console.

Il codice è in `App/Model/PersonalCopy.swift`. Non risulta un esito di prova su un secondo Mac.
