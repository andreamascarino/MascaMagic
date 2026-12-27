---
type: Debito
title: "Licenza della voce «Paola»: da chiudere negli avvisi"
description: "Che cosa è già chiaro sulla licenza della voce e che cosa manca; da leggere prima di pubblicare un DMG."
tags: [licenze, voce, release]
status: draft
generated: { by: "coordinatore-claude", at: "2026-12-27T08:43:57Z" }
---

# Licenza della voce «Paola»: da chiudere negli avvisi

**Verificato il 27/12/2026**, leggendo le due schede pubblicate su Hugging Face:
- il set di dati della voce italiana è dichiarato **CC0 1.0** ([set di dati](https://huggingface.co/datasets/paolapersico1/Voice-Dataset-Italian));
- la voce è però un affinamento di un modello inglese, `hifi_tts_92`, basato sulla voce di un altro set di dati, Hi-Fi TTS ([scheda della voce](https://huggingface.co/rhasspy/piper-voices/blob/main/it/it_IT/paola/medium/MODEL_CARD)).

**Che cosa manca:** leggere le condizioni di Hi-Fi TTS, che potrebbero chiedere una citazione, e aggiornare [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md), dove la licenza risulta ancora «da verificare». CLAUDE.md dice lo stesso.

**Effetto:** fino ad allora nessuna release pubblica con la voce. La 0.1.0 pubblica non la contiene.

Se servisse toglierla, senza il passo «Voce inclusa» l'app ripiega sulla voce del Mac. I criteri per sceglierne un'altra sono in [voce parlata](../decisioni/voce-parlata.md).
