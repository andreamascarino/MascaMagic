---
type: Operativo
title: "Ripresa del progetto"
description: "Una pagina per ripartire: stato, cose aperte, divieti e primo passo; da leggere per prima."
tags: [ripresa, stato, consegna]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Ripresa del progetto

## A che punto siamo
Il progetto è chiuso alla **0.2.0** e a riposo dal 22/12/2026. Il codice è tutto su `main`, CI verde. Il proprietario ha provato la build 42 con la Brother su un Mac Intel e ha detto di chiudere; la build 43 contiene la stessa app. Nessuno sprint è in corso.

## Che cosa resta aperto
1. [HP mai provata](../debiti/hp-mai-provata.md), e app mai provata su un Mac Apple Silicon: è il rischio maggiore.
2. [Prove mancanti](../debiti/prove-mancanti.md) su invio per posta, conversioni e voce.
3. [Licenza della voce](../debiti/licenza-voce.md): quasi chiarita, da chiudere prima di una release pubblica.
4. [Firma ad hoc](../debiti/firma-ad-hoc.md): permessi da ridare a ogni build.
5. [DMG in scadenza](../debiti/dmg-in-scadenza.md) il 22/03/2027.
6. [Documenti disallineati](../debiti/documenti-disallineati.md).

Sprint non iniziati: 3, 4 e 11 della [ROADMAP](../../ROADMAP.md).

## Che cosa si prova solo con uno scanner vero
- Tutto il percorso eSCL sulla HP: richiesta accettata, tempi, misure del piano, alimentatore.
- ImageCaptureCore, che la CI può solo compilare.
- Gli [errori della Brother](../debiti/errori-brother.md): inceppamento, coperchio aperto, scanner occupato.

## Che cosa non va mai fatto
- Mettere la chiave dell'API o una copia personale nel repository, in un artifact, in una release o in un registro.
- Scrivere fatti personali: il repository è pubblico.
- Pubblicare una release o unire codice su `main` senza il sì del proprietario.
- Dichiarare finito un lavoro con test o CI rossi, o dire «funziona» di ciò che è solo compilato.
- Collegare all'app il motore della voce (GPL), o aggiornarlo oltre la 1.13.8 senza verificare l'italiano.
- Far inviare, cancellare o pagare l'assistente senza una richiesta della persona.
- Riaccendere l'ascolto da solo all'avvio.

## Da dove ripartire
1. Leggere [CLAUDE.md](../../CLAUDE.md), la tabella della [ROADMAP](../../ROADMAP.md) e l'[indice](../index.md).
2. Chiedere al proprietario se nel frattempo ha installato l'app sul secondo Mac e com'è andata con la HP: **qui l'esito non è noto**.
3. Se la scansione non parte, farsi mandare il registro con il blocco di [docs/prova-escl.md](../../docs/prova-escl.md) e correggere da quello.
4. Se funziona, il passo naturale è lo Sprint 3. Prima di scrivere codice, controllare con i comandi di [verifica](verifica.md) che tutto sia ancora verde.
