# Memoria del progetto

Schede brevi, una cosa per scheda. Per riprendere il lavoro partire da [Ripresa](operativo/ripresa.md).

Regole e scelte tecniche restano in [CLAUDE.md](../CLAUDE.md), gli sprint in [ROADMAP.md](../ROADMAP.md): qui non si ricopiano. «Il proprietario» è la persona per cui si lavora. Dove una scheda non dice «verificato» o «provato», il contenuto viene dalle note di lavoro. Il repository è pubblico: nessun dato personale o segreto in queste schede.

## Operativo

- [Ripresa del progetto](operativo/ripresa.md): una pagina per ripartire: stato, cose aperte, divieti e primo passo; da leggere per prima.
- [Verificare e fare una versione](operativo/verifica.md): comando per Linux, che cosa richiede un Mac e passi per il DMG; da leggere prima di dichiarare finito un lavoro.
- [Fermo immagine del 27/12/2026](operativo/fermo-immagine.md): rami, pull request, filoni e lavori a orario al momento della consegna; da leggere per sapere che nulla è rimasto a metà.
- [Come si fa una prova sul Mac](operativo/prove-dal-vero.md): come preparare una prova per il proprietario e che cosa chiedere indietro; da leggere prima di consegnare un DMG.

## Progetto

- [Che cos'è MascaMagic](progetto/scopo.md): scopo, utente tipo e parti dell'app; da leggere per prima, insieme a VISION.md.
- [Versioni e pull request](progetto/versioni.md): quali versioni esistono, che cosa contengono e da quale commit; da leggere prima di pubblicare o di cercare un DMG.

## Decisioni

- [Tre motori di scansione, scritti da noi](decisioni/tre-motori.md): perché eSCL, Brother e ImageCaptureCore dietro una sola interfaccia; da leggere prima di toccare i motori.
- [Interfaccia a tasti grandi](decisioni/interfaccia.md): le preferenze del proprietario su schermate e tasti, con il perché; da leggere prima di cambiare una schermata.
- [Poche opzioni di scansione, il resto automatico](decisioni/opzioni-scansione.md): quali scelte vede l'utente e quali decide l'app; da leggere prima di aggiungere un'opzione.
- [Nome MascaMagic e icona del cappello](decisioni/nome-e-icona.md): da dove vengono nome, icona e personaggio; da leggere se si tocca la grafica o si trova il nome vecchio.
- [Che cosa converte e che cosa no](decisioni/converti.md): formati accettati da «Converti» e limiti accettati; da leggere prima di aggiungere un formato.
- [Assistente con Claude dentro l'app](decisioni/assistente.md): perché l'assistente usa Claude via rete e quali limiti ha; da leggere prima di toccare Assistant.
- [Chiave nel Portachiavi e copia personale](decisioni/chiave-e-copia-personale.md): dove vive la chiave dell'API e come si porta l'app su un altro Mac; da leggere prima di toccare attivazione o DMG.
- [Voce Piper «Paola» dentro l'app](decisioni/voce-parlata.md): perché quella voce e non un'altra; da leggere prima di cambiare voce o motore.
- [Ordini a voce e ascolto a comando](decisioni/ordini-a-voce.md): come deve comportarsi l'ascolto e quali scelte precedenti sono superate; da leggere prima di toccare HatEar o QuickCommand.
- [Idee rimandate o scartate](decisioni/idee-rimandate.md): che cosa è già stato valutato e perché non si è fatto; da leggere prima di riproporlo.
- [Come vuole lavorare il proprietario](decisioni/metodo-di-lavoro.md): regole su ruoli, modelli, approvazioni e prove; da leggere prima di pianificare uno sprint.

## Sistema

- [Mappa del codice](sistema/architettura.md): dove sta che cosa e da quale file partire; da leggere prima di aprire il codice.
- [Che cosa sappiamo dei due scanner](sistema/scanner.md): fatti misurati sulla Brother e stato della HP; da leggere prima di una prova o di una correzione ai motori.
- [CI, release e stranezze dei runner](sistema/ci-e-release.md): come si comportano i workflow e come leggere un rosso; da leggere quando la CI fallisce o resta in coda.
- [Dove sono tavole e prove grafiche](sistema/materiali-grafici.md): il ramo con icone, tavole e personaggio; da leggere se si rimette mano alla grafica.

## Debiti

- [HP Envy e Apple Silicon mai provati](debiti/hp-mai-provata.md): che cosa è solo ipotesi sulla HP e come scoprirlo in un giro; da leggere quando lo scanner è disponibile.
- [Funzioni senza un esito di prova](debiti/prove-mancanti.md): che cosa il proprietario ha confermato e che cosa no; da leggere prima di dire che una funzione va.
- [Licenza della voce «Paola»: da chiudere negli avvisi](debiti/licenza-voce.md): che cosa è già chiaro sulla licenza della voce e che cosa manca; da leggere prima di pubblicare un DMG.
- [Firma ad hoc: permessi da ridare a ogni build](debiti/firma-ad-hoc.md): perché Schermo e Accessibilità smettono di valere e quali rimedi esistono; da leggere se un permesso sembra acceso ma non va.
- [Codici d'errore Brother non confermati](debiti/errori-brother.md): quali errori della Brother sono una mappatura provvisoria; da leggere per lo Sprint 3.
- [Il DMG finale scade il 22/03/2027](debiti/dmg-in-scadenza.md): la 0.2.0-43 esiste solo come artifact; da leggere se il link non funziona più.
- [Documenti rimasti indietro](debiti/documenti-disallineati.md): punti in cui VISION, CLAUDE.md, agenti e guide non dicono più il vero; da leggere prima di fidarsi di un documento.
