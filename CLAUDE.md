# MascaMagic — istruzioni per Claude Code

Tutto in italiano: codice commentato, documenti, commit, messaggi, prompt.
Fonti di verità: [VISION.md](VISION.md) (cosa e perché), [ROADMAP.md](ROADMAP.md) (sprint e stato), questo file (come).

## Stack (deciso, non cambiarlo)
- Swift 6 (language mode 6), SwiftUI, macOS 14+, binario universale arm64 + x86_64.
- Tre motori dietro un'unica interfaccia `ScanEngine`, scoperta unificata (un solo elenco, una voce per dispositivo fisico); priorità **eSCL → Brother nativo → ImageCaptureCore**:
  1. client eSCL/AirScan nostro (HTTP + XML, Bonjour `_uscan._tcp`, `_uscans._tcp`);
  2. client del protocollo di rete Brother nostro (TCP 54921, Bonjour `_scanner._tcp`), dalla documentazione open source del protocollo (github.com/grk/brother-escl, ricavata da una MFC-9340CDW gemella; brother-scand). **Verificare le licenze prima di riusare codice; nel dubbio reimplementare dalla descrizione.**
  3. ImageCaptureCore per ciò che macOS vede già (USB, driver ICA).
- Output: JPG con ImageIO, PDF con PDFKit (`PageExporter`). Nessuna libreria esterna collegata; unica eccezione il programma separato della voce (vedi «Il Cappello»).
- Niente App Sandbox, firma ad hoc, nessuna notarizzazione.
- Progetto Xcode generato con XcodeGen da `project.yml`; `.xcodeproj` e `App/Info.plist` sono generati e non si committano.
- Logica nel pacchetto SwiftPM `Packages/MascaMagicCore`, separato dall'app. Modelli e client di protocollo non dipendono da framework solo Apple dove evitabile: il pacchetto compila e passa i test anche su Linux. Il codice solo Apple va dietro `#if canImport(...)`.
- Info.plist: `NSLocalNetworkUsageDescription` in italiano, `NSBonjourServices` con `_uscan._tcp`, `_uscans._tcp`, `_scanner._tcp`.

## Struttura
```
App/                         app SwiftUI: inizio a tre tasti (HomeView), ScanView, ConvertView, SearchView; stile in Views/Theme.swift
  Model/                     AssistantModel e AssistantSupport (trasporto URLSession, Portachiavi, fatti del Mac, schermata, voce), AppModel, ConvertModel, DocumentTools (Vision, conversioni PDF/Word, archivio), ExternalConverters (Pages, Numbers, Keynote, LibreOffice), MailComposer
Packages/MascaMagicCore/      logica e test
  Sources/MascaMagicCore/
    Models/                  ScannerDevice, ScanSettings, ScannedPage, ScanError
    Engine/ScanEngine.swift  interfaccia comune
    Brother/                 BrotherProtocol, BrotherClient, BrotherScanEngine (TCP 54921)
    HTTP/                    HTTPMessage (HTTPTransport), HTTPClient (HTTP/1.1 sopra ByteStream, niente URLSession)
    ESCL/                    ESCLCapabilities, ESCLStatus, ESCLScanRequest, ESCLClient, ESCLScanEngine, ESCLDiscovery, BonjourESCLBrowser
    ImageCapture/            ImageCaptureScanEngine (solo macOS), ImageCaptureMapping (logica pura)
    Settings/                ScanPreferences
    Assistant/               il Cappello: AssistantEngine (API Messages di Claude), AssistantPrompt, AssistantReplyParser, JSONValue
    Library/                 DocumentIndex (archivio JSON dei documenti salvati, ricerca), TextReflow (testo dei PDF in paragrafi), ConversionFormats (estensioni convertibili in PDF e strada per ognuna)
    Discovery/               UnifiedDiscovery (unione per physicalKey e alias, priorità, ripiego automatico)
    Diagnostics/             DiagnosticLog (hex dump dello scambio)
    Mock/                    MockScanEngine, TestPattern
    Output/                  PageExporter, ColorConversion (solo macOS), PageCleanup (bordi e livelli; analisi pura, provata su Linux)
    Transport/               ByteStream, ByteReader, ScriptedByteStream (server finto), NetworkByteStream
  Sources/mascamagic-diag/    strumento diagnostico da Terminale (nel DMG in Strumenti/)
docs/prova-brother.md        blocco unico per la prova sulla MFC-9140CDN
docs/prova-escl.md           blocco unico per la diagnosi di uno scanner eSCL
docs/installazione.md        installazione su Mac (quarantena, Gatekeeper, rete locale)
docs/icona/AppIcon.svg       sorgente dell'icona (le PNG in App/Assets.xcassets/AppIcon.appiconset derivano da qui)
project.yml                  XcodeGen
.github/workflows/           ci.yml, release.yml
.claude/                     agenti e permessi
```

## Dati verificati sullo scanner di prova
- Brother **MFC-9140CDN** in rete via Ethernet. Mac di prova: iMac Pro Intel, macOS 15.7.9.
- Non annuncia eSCL. Annuncia `_scanner._tcp` su `BRN30055C4D3DCF.local` porta **54921**, TXT `button=T feeder=T flatbed=T`.
- Alla connessione TCP sulla 54921 risponde `+OK 200`.
- Brother non pubblica più driver macOS per questo modello.
- Prova reale dell'11/12/2026 con `mascamagic-diag` (piano, 150 DPI): **riuscita**. Fatti verificati:
  - Bonjour: istanza «Brother MFC-9140CDN», TXT `txtvers=1 ty=Brother MFC-9140CDN mfg=Brother mdl=MFC-9140CDN button=T feeder=T flatbed=T`, `adminurl=http://BRN30055C4D3DCF.local./`.
  - Geometria identica alla MFC-9340CDW: `300,300,2,209,2480,291,3437,` e `150,150,2,209,1240,291,1718,` (piano 209 × 291 mm). La risposta alla query arriva dopo circa 2,5 s.
  - Record dati di tipo `0x64`, intestazione `64 07 00 <pagina u16 LE> 84 <righe u32 LE> <lunghezza u16 LE>`; la pagina parte da 1. Fine pagina `82 07 00 01 00 84 00 00 00 00`, fine lavoro `80`.
  - A4 a 150 DPI: regione 1232 × 1718, ricevute 1717 righe, JPEG a colori di circa 1 MB in 8 s.
  - App provata da Andrea l'11/12/2026: piano e alimentatore funzionano (ADF: due fogli per scansione, pagine accodate).
  - Con l'alimentatore vuoto la query dichiara sorgente `2` (piano) anche se si voleva l'ADF: lo scanner sceglie da solo. Con `y2 = 0` il JPEG dichiara 11000 righe anche dal piano; valgono le righe del contatore.
  - Orientamento dei fogli: nell'alimentatore lato stampato verso l'alto, sul vetro verso il basso. Pagine quasi bianche con testo speculare = foglio al contrario, non un difetto del software.
  - Ancora da verificare: codici di stato d'errore (inceppamento, coperchio), saluto da occupato.
- Secondo scanner: HP Envy di modello ignoto su un Mac Apple Silicon. **Nessuna prova possibile prima dell'installazione**: tutto ciò che riguarda eSCL è verificato solo con il server finto.

## eSCL: scelte da ricordare
- Fixture di capabilities ricostruite a mano sul formato dei dump pubblici (HP ENVY 6000 solo piano, ENVY Pro 6400 con ADF, Kyocera, Epson, Canon): non sono dump letterali.
- Ordine degli elementi di `ScanSettings` uguale a quello di sane-airscan (letto per i fatti, nessun codice copiato): Version, ScanRegions, InputSource, ColorMode, DocumentFormat, DocumentFormatExt, XResolution, YResolution, Duplex. Dopo un 409/400 si riprova una volta con la richiesta minima.
- Dal piano si chiede UNA sola pagina e poi si cancella il job; dall'alimentatore si continua fino a 404/410. Un 503 su NextDocument significa «sto ancora lavorando».
- Alimentatore, dopo almeno una pagina: un 404 con lo scanner ancora in `Processing` si riprova fino a 3 volte; un inceppamento dichiarato solo dallo stato diventa errore (le pagine restano); una connessione caduta è fine normale solo se lo stato dà il lavoro `Completed` con lo stesso numero di pagine.
- Della `Location` del job si usa solo il percorso; host, porta e TLS restano quelli in uso.
- Con il JPEG il bianco e nero si chiede come `Grayscale8`: la conversione la fa l'app.
- TLS verso lo scanner: qualsiasi certificato è accettato e la versione minima è TLS 1.0 (dispositivo della rete locale scelto dall'utente, nessuna credenziale inviata).
- Ripiego automatico in `UnifiedDiscovery.scan(_:settings:)`: passa al collegamento successivo solo per `.unreachable`, `.timeout`, `.protocolViolation`, `.unsupportedSetting`, `.deviceNotFound`, `.noEngineAvailable`, `.io`, e solo se non è ancora arrivata una pagina.
- ImageCaptureCore non si può esercitare in CI: la CI ne garantisce solo la compilazione.

## Interfaccia: scelte da ricordare
- Utente finale poco pratico di computer: tasti alti almeno 48 punti, testo da 16 in su, aspetto chiaro fisso (`preferredColorScheme(.light)`), corallo `Theme.coral` solo per l'azione principale.
- La schermata di scansione conserva l'impianto di sempre (anteprima, colonna opzioni, barra in basso): cambiano solo misure e stile.
- Barra in basso della scansione: i tasti non si spostano mai. Stato e avanzamento stanno in una riga sopra i tasti; «Annulla» prende il posto di «Scansiona». Le opzioni si aprono dentro il riquadro (niente menu di sistema, che ad Andrea stonano).
- Opzioni di scansione: si vedono solo «Vetro / Fogli multipli», «Colore / Bianco e nero» e JPG/PDF. Il resto, salvo «Opzioni avanzate», lo decide `ScanSettings.automatic`: A4, 300 DPI dal vetro e 200 dall'alimentatore, qualità 85%, un solo PDF; «Bianco e nero» è in toni di grigio.
- Pulizia automatica (`PageCleanup`): toglie solo strisce scure ai bordi fino al 6% e schiarisce la carta solo se la riconosce; raddrizza fino a 15 gradi se i contorni hanno una direzione chiara (oltre 5 gradi serve più certezza; altrimenti non tocca) e sposta la pagina se un pezzo uscirebbe dal bordo; se a un A4 mancano pochi millimetri lo riporta intero, con il bianco sopra dal vassoio e sotto dal vetro.
- Taglio in alto (prova di Andrea del 22/12/2026, Brother, vassoio): foglio storto di circa 1 grado e intestazione tagliata; si chiede già l'area più alta possibile (`y1 = 0`), quindi i primi millimetri non li consegna lo scanner. Ciò che manca non si ricostruisce: la riga di stato avvisa e consiglia il vetro (`cutPageWarning`).
- PDF cercabile: Vision legge le pagine appena arrivano (`PageTextReader`), il testo finisce invisibile sotto l'immagine. I PDF nostri si riconoscono dal creatore `PageExporter.pdfCreator`: in «Da PDF a Word» il loro testo si tratta come riconosciuto, non come formattato.
- Ritaglio (richiesta di Andrea, 22/12/2026): tasto «Ritaglia» sopra l'anteprima, `CropEditor` con quattro angoli da trascinare, griglia in terzi, «Annulla», «Tutta la pagina», «Ritaglia qui». Il riquadro resta sempre un rettangolo: uno scanner non ha prospettiva e quattro angoli liberi deformerebbero la pagina. Si può rifare: `ScannedPage.crop` si applica alla pagina intera, prima del giro.
- Rotazione a mano (22/12/2026): tasto «Ruota» accanto a «Ritaglia», `TiltEditor` (si trascina il foglio, oppure cursore e due tasti da mezzo grado, fino a 30 gradi); `ScannedPage.manualTilt` si somma al raddrizzamento automatico.
- Finestra: `WindowKeeper` la apre a 1440 × 960 (entro il 94% dello schermo) la prima volta e poi salva misura e posizione in `finestraPrincipale2`; per imporre di nuovo una misura a tutti si cambia la chiave.
- «Opzioni avanzate» (Andrea, 22/12/2026): tasto fisso in fondo alla colonna di destra, chiuse di base; aperte prendono il posto delle altre opzioni, così niente si sposta. `AdvancedOptions` (pacchetto, con test): risoluzione, formato, nero puro (un bit nel PDF), qualità, tre correzioni, «Torna ai valori normali». Si propongono solo i valori dichiarati dallo scanner. Le correzioni e il formato viaggiano dentro `ScannedPage`.
- Tutto cresce con la finestra (22/12/2026): `ContentView` calcola `uiScale` (`Theme.scale`, base 1180 × 800, da 1 a 1,8) e le viste moltiplicano ogni misura per `u`; `BigButtonStyle` lo fa da sé, quindi ai suoi parametri non si aggiunge `* u`.
- Versioni: `CFBundleShortVersionString` si alza a mano in `project.yml`, il numero di build è quello dell'esecuzione di `release.yml`; il DMG si chiama `MascaMagic-<versione>-<build>.dmg` (nella release pubblica resta `MascaMagic.dmg`). A ogni versione aggiornare `docs/novita.md`. `release.yml` monta il DMG finito e si ferma se un programma dentro non è arm64 + x86_64.
- Miniature: freccia tonda sempre visibile = gira di un quarto in senso orario; clic = pagina in grande; spunta in alto a sinistra = entra nel file salvato (le nuove arrivano spuntate); × grande al passaggio del mouse = elimina. Dopo un salvataggio riuscito le pagine salvate spariscono, quelle senza spunta restano.
- Converti: verso PDF con ImageIO/PDFKit (foto e PDF, anche più insieme) e con la stampa su file di `NSTextView` per i testi letti da `NSAttributedString` (docx, doc, odt, rtf, html, txt, md, tex: coprono anche WordCraft di ArtCraft, che salva in docx). Pages, Numbers e Keynote, più Excel e PowerPoint, si fanno aprire ed esportare all'app Apple con AppleScript via `osascript` (`ExternalConverter`, serve `NSAppleEventsUsageDescription`; l'app si cerca per identificativo nuovo `com.apple.Pages` e vecchio `com.apple.iWork.Pages`); fogli e presentazioni di OpenOffice (ods, odp…) passano da `soffice --headless` se LibreOffice è installato. Se il programma manca l'errore dice quale serve. L'elenco delle estensioni e la scelta della strada stanno in `ConversionFormats` (pacchetto, con test). Più documenti insieme diventano un solo PDF. Da PDF a Word: dalle pagine con testo vero si tengono grassetto, corsivo, dimensione dei caratteri e a capo (`PDFPage.attributedString`, caratteri riportati a Helvetica); dalle pagine scansionate solo il testo (Vision); niente immagini, tabelle, colonne, colori. Scritto in docx da `NSAttributedString`.
- Cerca: trova solo i documenti salvati dall'app; il testo si legge al salvataggio e finisce in `~/Library/Application Support/MascaMagic/documenti.json`.
- Niente di tutto questo è provato su un Mac: la CI garantisce solo che compili.

## Il Cappello (assistente): scelte da ricordare
- Schermata «Chiedi a MascaMagic» (`AssistantView`, personaggio disegnato in `HatView` e `HatFaces`): risponde ai dubbi sul Mac un passo alla volta.
- Personaggio: stile squadrato, venti umori (`HatMood`); il modello ne sceglie solo alcuni (`HatMood.perIlModello`), gli altri li decide l'app (saluto, attesa, lettura, sonno, senza rete). Gli occhiali gialli stanno sulla tesa e scendono sugli occhi solo quando legge (`portaGliOcchiali`).
- Modello `claude-opus-5-5`, effort `high`, senza streaming, `fallbacks: "default"`; ricerca web limitata a `support.apple.com`. Swift non ha un SDK ufficiale: richiesta HTTP diretta a `/v1/messages` (URLSession nell'app, `AssistantTransport` nel pacchetto per i test).
- A ogni conversazione l'app allega i fatti del Mac (versione di macOS, modello, app, stampanti); mai dati personali. La schermata si allega a ogni domanda finché «Guardo lo schermo» è acceso, e lo è in partenza (ScreenCaptureKit, escluse le finestre dell'app).
- La risposta è un oggetto JSON (umore, frase, passi con azione facoltativa); il parser è tollerante e ripiega sul testo libero. Le azioni sono solo aperture innocue (pannello delle Impostazioni, app, cartella, pagina Apple) e partono solo quando l'utente preme il tasto.
- La chiave dell'API sta solo nel Portachiavi del Mac (schermata di attivazione): **mai nel repo, nel DMG pubblico, nei log o in UserDefaults**. Unica eccezione voluta da Andrea: la «copia personale» (menu Assistente → «Prepara una copia per un altro Mac…», `PersonalCopy`), un DMG creato in locale con la chiave in `Contents/Resources/chiave-cappello.txt`, rifirmato ad hoc e mai pubblicato; al primo avvio l'app sposta la chiave nel Portachiavi. Portato con una chiavetta USB non ha la quarantena e si apre con un doppio clic. La voce (servizio `it.mascamagic.MascaMagic.assistente`, account `chiave-api`) è creata con accesso aperto, non legato alla firma: con la firma ad hoc ogni versione ha una firma diversa e macOS chiederebbe la password del Mac a ogni aggiornamento.
- Scelte di Andrea dopo la prima prova (16/12/2026): l'assistente si chiama **MascaMagic**, mai «il cappello», in tutti i testi che l'utente vede e nel prompt; il personaggio si disegna da solo, senza il quadrato corallo dell'icona; la voce è la migliore italiana installata (`HatVoice.bestItalianVoice`, premium → ottimizzata → normale, scartate le Eloquence), con il menu Assistente → «Scegli una voce migliore…»; quando l'app va in secondo piano con dei passi in corso compare `CompanionPanel`, una finestrella sempre sopra le altre app con il passo e i tasti, che sparisce tornando all'app.
- Voce propria: scelta finale di Andrea il 16/12/2026 «Paola calma, meno acuta». Storia: prima aveva scelto una voce Kokoro («Maschietto C»), bella ma lenta a partire (2 s con il modello pieno, oltre 9 s con quello int8) e l'ha scartata dicendo che la voce deve partire subito e che le parole si devono capire bene (chiarezza prima del brio). `BundledVoice` avvia per ogni frase il programma `Contents/Resources/Voce/mascamagic-voce` (sherpa-onnx **v1.13.8**: dalla 2.0 non include più eSpeak NG e non sa leggere l'italiano, quindi la versione resta fissata) con la voce Piper `it_IT-paola-medium` (`voce.onnx`), tempo 0,88 e tono +2 semitoni (ritocco dell'intestazione del WAV); meno di 1 s per partire. Il primo pezzo letto è corto apposta. Tutto entra nell'app solo in `release.yml` (passo «Voce inclusa», con prova di sintesi sul runner): la build di CI non ha la voce e ripiega su quella del Mac. Il motore è un programma separato perché contiene eSpeak NG (GPL 3): non va collegato all'app; avvisi in THIRD_PARTY_NOTICES.md (licenza del set di dati della voce ancora da verificare prima di una release pubblica). Aggiunge circa 160 MB all'app.
- Permesso «Registrazione schermo» (prova di Andrea, 16/12/2026): con la firma ad hoc ogni nuova build è per macOS un'app diversa, quindi il permesso della versione precedente resta acceso in elenco ma non vale. `ScreenGrabber.requestPermission` cancella la voce vecchia con `tccutil reset ScreenCapture <bundle id>`, richiede il permesso e apre il pannello; la spiegazione sta nei passi. La soluzione definitiva sarebbe una firma con certificato stabile (servono segreti nel repo, che può mettere solo Andrea).
- Scelte di Andrea del 16/12/2026 sera: «Guardo lo schermo» è acceso in partenza e resta acceso (preferenza `assistenteGuardaLoSchermo`); se il permesso manca lo si chiede una volta per apertura, poi le domande partono senza schermata. Mentre c'è la finestrella `CompanionPanel` la finestra grande si nasconde (`orderOut`, non chiusa) e ricompare con «Torna a MascaMagic» o riattivando l'app: la finestra «si trasforma» nel banner, non si duplica.
- Prova di Andrea del 17/12/2026: nascondendo la finestra grande l'app si chiudeva (per macOS `orderOut` dell'unica finestra conta come «ultima finestra chiusa» e `applicationShouldTerminateAfterLastWindowClosed` rispondeva sì): ora risponde no finché `CompanionPanel.isHoldingMainWindow`. Inoltre l'assistente non sapeva che scansione, Converti e Cerca sono funzioni dell'app: il prompt ora le descrive e c'è l'azione `mascamagic` (`AssistantFeature`: scansione, converti, cerca) che apre la schermata; per queste richieste non deve spiegare strade di macOS.
- Domande a voce (richiesta di Andrea, 17/12/2026): tasto «Parla» accanto al campo di scrittura. `HatEar` usa `SFSpeechRecognizer` in italiano con `AVAudioEngine` (sul Mac quando `supportsOnDeviceRecognition`, altrimenti servizio di Apple), scrive le parole nel campo mentre si parla e dopo 1,8 s di pausa manda la domanda da solo; premuto di nuovo manda subito. In più (scelta di Andrea) il microfono è acceso in partenza (`listensByItself`, preferenza `assistenteAscoltaDaSolo`): con la schermata in vista MascaMagic si mette in ascolto da solo all'apertura e dopo ogni risposta senza passi, e se non sente niente smette in silenzio. Schermo e microfono sono due interruttori piccoli sotto «Leggi ad alta voce», che resta grande perché è quello che l'utente può voler spegnere. Servono `NSMicrophoneUsageDescription` e `NSSpeechRecognitionUsageDescription`. Le chiusure chiamate dal sistema (tap dell'audio, esito del riconoscimento, permessi) si creano in funzioni `nonisolated`, altrimenti erediterebbero il MainActor e l'app si fermerebbe.
- Modalità a voce (richiesta di Andrea, 17/12/2026: «sempre aperto», «fa le cose per me ascoltandomi», resta in alto a destra finché non lo chiudo o dico «ok grazie»). Con il microfono acceso l'ascolto è continuo sulla schermata; dal primo ordine a voce parte la sessione (`voiceSession`): la finestrella resta sopra le altre app, l'ascolto continua anche lì e le azioni della risposta si eseguono da sole (`handleSpoken`, `performAll`). La domanda arriva al modello con il segno `[A VOCE]` ed effort `low` per rispondere in fretta. Azioni in più: `posta` (nuovo messaggio via `mailto:`), `scrivi` (testo battuto con eventi di tastiera; con `dove: testo` prima un clic nella zona di testo più grande della finestra, trovata con l'Accessibilità), `tasto` (elenco chiuso `AssistantKey`). In più (Andrea: «ok aggiungiamolo») `clic`: preme ciò che ha quel `nome` cercandolo nell'app davanti con l'Accessibilità (finestra in uso, poi barra dei menu) e, se il modello ha visto la schermata, usa il punto `x`,`y` in millesimi per scegliere tra più candidati o come ripiego; se il punto è sotto la finestrella la si nasconde un attimo. Con `"continua": true` l'app esegue, rimanda la schermata nuova e il modello prosegue (al massimo 6 giri). Guardia nell'app oltre che nel prompt: `AssistantReply.servePermesso` blocca il clic su nomi delicati (invia, elimina, paga…) se la persona non l'ha chiesto con parole sue. Tutto in `HatHands`; serve il permesso «Accessibilità», da ridare a ogni build con la firma ad hoc. Regola nel prompt: mai inviare, cancellare o pagare di propria iniziativa. Il riconoscimento non è più obbligato sul Mac (quello di Apple in rete capisce meglio). Nessuna di queste cose è provata su un Mac.
- Ordini a voce eseguiti subito (Andrea, 17/12/2026: capisce meglio le parole ma «è un po' lento a rispondere», vuole che un ordine «lo facesse subito senza ragionare»). Tre cose: (1) `QuickCommand` (pacchetto, con test) riconosce gli ordini semplici e l'app li esegue senza chiamare il modello: aprire un'app o una cartella, nuovo messaggio di posta, «scrivi …» con un testo corto, pochi tasti innocui, scansione; nel dubbio torna `nil` e decide il modello; l'invio e tutto ciò che cancella o manda restano al modello. L'ordine eseguito si annota nella conversazione con `AssistantEngine.record`. (2) Per gli altri ordini a voce la richiesta è «veloce»: `speed: "fast"` (modalità rapida di Opus 5.5, prezzo doppio), effort `low`, niente ricerca in rete, `cache_control` in cima; se l'API la rifiuta (400) o il limite è pieno si riprova subito con quella normale. Su Opus 5.5 il ragionamento non si può spegnere. (3) Al primo giro a voce la schermata non si allega: se serve, il modello risponde con `continua` e nessun passo e la riceve. La pausa che chiude la frase è 1,2 s durante la sessione a voce (1,8 s altrimenti). Non provato su un Mac.
- Ascolto solo a comando (Andrea, 22/12/2026: «non va bene che mascamagic sia sempre in ascolto»). **Sostituisce** l'ascolto acceso in partenza descritto sopra: niente più `listensByItself` né interruttore «Microfono». L'app parte senza ascoltare; il tasto «Parla» accende `voiceSession`, che resta aperta (anche sopra le altre app, riaprendo il microfono dopo ogni frase) finché si ripreme il tasto, si chiude la finestrella, si esce dalla schermata o si dice «ok chiudi», «grazie MascaMagic» e simili (`QuickCommand.isGoodbye`, con test). Chiudere ferma anche l'ordine a voce in corso. Aprire una schermata di MascaMagic (scansione, converti, cerca) chiude l'ascolto: lì non c'è il tasto per spegnerlo.
- «Ok fatto» non chiude (Andrea, 22/12/2026). `QuickCommand.isStepDone` («fatto», «ok», «ci sono», «e adesso?»…) con un passo in corso porta al passo dopo, senza passi va al modello, che prosegue. Chiudono solo i congedi espliciti («ok chiudi», «grazie MascaMagic», «basta così»); «ok grazie» chiude solo se non c'è un passo in corso. Il `fine` del modello vale solo se `QuickCommand.allowsClosing`: prima era lui a chiudere su «ok fatto».
- Schermo e finestre (Andrea, 22/12/2026: «mi dice che deve poter vedere lo schermo per chiudere una finestra» con «Schermo: sì»). «Sì» era solo la preferenza: ora il tasto mostra «manca il permesso» quando macOS lo nega (`screenAllowed`, riletto a ogni ritorno sull'app) e premendolo si chiede. Il permesso si azzera e si richiede una sola volta per apertura: rifarlo cancellerebbe quello appena dato. Per chiudere o ridurre una finestra basta l'Accessibilità (`AssistantKey.chiudifinestra`, `chiudischeda`, `riducifinestra`, `esciapp`; «chiudi la finestra», «il tasto rosso chiudi», «chiudi questa» sono anche `QuickCommand`). Se davanti c'è MascaMagic, il comando vale per la finestra dell'app subito dietro (`HatHands.bringAppBehindToFront`), mai per la sua. Se il modello chiede la schermata e non c'è, prima gli si dice di provare senza.
- Precedenza alla voce della persona (Andrea, 22/12/2026: «sempre priorità alla mia voce anche quando sta ragionando o parlando»). Con l'ascolto acceso il microfono non si chiude mai: si riapre appena finita ogni frase, anche mentre MascaMagic parla, ragiona o lavora. (1) Se parla lui, `EchoFilter` (pacchetto, con test) toglie dal testo sentito le parole che sta dicendo; tace con una parola forte («aspetta», «stop», «no», «apri»…), con tre parole nuove di fila o con due confermate dall'aggiornamento dopo. Niente cancellazione d'eco di AVAudioEngine: da qui non si può provare e può cambiare il suono di tutto il Mac. (2) Se ragiona, la richiesta si annulla e se ne manda una sola con ordine e aggiunta (`restart`); la nuova aspetta la fine della vecchia per non rovinare la cronologia. (3) Se sta eseguendo, la frase va in `pending` e passa davanti ai giri successivi. (4) `QuickCommand.isStop` ferma il lavoro senza chiudere l'ascolto; «basta» chiude solo se non stava facendo né dicendo niente. (5) Se la risposta arriva mentre la persona parla, si aspetta la fine della frase (al massimo 8 s), e non le parla mai sopra. `lastQuestion` resta solo l'ultima frase, perché decide i permessi per inviare e cancellare. Non provato su un Mac.
- Passando il mouse sul personaggio (schermata e riquadro della home) `HatView(isCrazy:)` lo fa ridere e agitare.
- La cronologia inviata all'API è solo in aggiunta: i messaggi già mandati non si modificano.
- Niente di tutto questo è provato su un Mac né con una chiave vera. Gli identificativi dei pannelli delle Impostazioni vanno verificati dal vero.

## Vincoli di ambiente
- Le sessioni girano su Linux in cloud: non compilano SwiftUI e non raggiungono gli scanner.
- Il pacchetto si prova anche in locale con Docker: `dockerd &` poi
  `docker run --rm -v "$PWD/Packages/MascaMagicCore:/pkg" -w /pkg swift:6.1 swift test --build-path /tmp/b`.
- **La compilazione vera è la CI** (GitHub Actions, runner `macos-15`, Xcode 16.4 fissato). Dopo ogni push leggere l'esito e correggere finché è verde. **Niente è finito con la CI rossa.**
- Prove su dispositivo reale: solo Andrea. Gli si prepara **un solo blocco** da incollare nel Terminale (zsh) o il DMG con passi esatti, e si chiede l'output. **Nei blocchi zsh niente righe di commento con `#`.**

## Comandi
| Cosa | Comando |
|---|---|
| Test pacchetto | `swift test --package-path Packages/MascaMagicCore` |
| Generare il progetto (Mac) | `xcodegen generate` |
| Build app (Mac) | `xcodebuild build -project MascaMagic.xcodeproj -scheme MascaMagic -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO` |
| Esiti CI | `gh api 'repos/andreamascarino/MascaMagic/actions/runs?per_page=5'` |
| Log di un job | `gh api repos/andreamascarino/MascaMagic/actions/jobs/<id>/logs` |
| Avviare la release | `gh api -X POST repos/andreamascarino/MascaMagic/actions/workflows/release.yml/dispatches -f ref=main` |
| Scaricare il DMG | `gh api repos/andreamascarino/MascaMagic/actions/runs/<id>/artifacts` → `archive_download_url` |

## Convenzioni di codice
- Concorrenza Swift 6 completa: tipi `Sendable`, attori per lo stato condiviso, `@MainActor` per l'interfaccia.
- Errori: sempre `ScanError` (typed throws dove possibile), messaggi in italiano.
- I motori di rete parlano con il trasporto attraverso un'astrazione, così i test usano un server finto in memoria.
- Test con Swift Testing (`import Testing`), nomi dei test in italiano.
- Ogni motore registra lo scambio nel `DiagnosticLog` quando la modalità diagnostica è attiva.

## Progetti con coordinatore
Ruoli definiti in `.claude/agents/`:
- **coordinatore** (fable, ripiego opus): unico interlocutore di Andrea. Legge VISION, ROADMAP e questo file, divide lo sprint in filoni indipendenti, decide quante regie attivare e le fa lavorare in parallelo, integra, controlla la CI, dà il debrief.
- **regia** (fable, ripiego opus): prende un filone, lo scompone in task con specifica chiusa (file toccati, interfacce, test attesi), li affida ai coder in parallelo, verifica i risultati, riferisce solo al coordinatore.
- **coder** (sonnet; opus solo per i task più difficili, su decisione della regia): implementa il task, esegue i test, riferisce alla regia. Non avvia altri agenti.

Regole:
- Filoni paralleli su file diversi; se due filoni toccano lo stesso file, il coordinatore stabilisce prima l'interfaccia comune.
- Ogni regia lavora su un proprio branch `sprintN/<filone>`; il coordinatore integra su `main`.
- Nessuno dichiara finito un lavoro con test rossi o CI rossa.
- Il coordinatore si ferma solo per: prova su dispositivo reale, decisione irreversibile, sprint chiuso.
- Debrief a ogni fermata: commit (hash e titolo) e stato CI/release con link; deviazioni e decisioni autonome; cosa serve da Andrea in un solo blocco; rischi e punti aperti; aggiornamenti a CLAUDE.md e ROADMAP.md; consumo (modelli per ruolo, regie attivate, compattazioni).
- Ogni prompt di sprint inizia con `/rename [MASCAMAGIC] Sprint N — titolo` e il brief ripete lo stesso tag nella prima riga.

## Budget e contesto
- Leggere solo i file che servono; per i log CI estrarre le righe `error:` invece di leggere tutto.
- Le regie passano ai coder specifiche brevi e chiuse, non la conversazione.
- I coder riferiscono in poche righe: file cambiati, test eseguiti con esito, dubbi.
- Opus per i coder solo quando il task è davvero difficile (parsing di protocollo binario ambiguo, concorrenza delicata).

## Istruzioni per la compattazione
Quando il contesto viene compattato, conservare sempre:
- sprint in corso e filoni attivi con il loro stato e branch;
- ultimo commit su `main` e stato dell'ultima CI;
- decisioni prese in autonomia e deviazioni dal brief, da riportare nel debrief;
- cosa si sta aspettando da Andrea;
- dati verificati sugli scanner emersi dalle prove.
Si possono scartare: log CI completi, output dei test passati, diff già integrati.
