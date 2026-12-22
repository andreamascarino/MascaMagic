import AppKit
import MascaMagicCore
import Observation

/// Stato della schermata «Chiedi al cappello».
@MainActor
@Observable
final class AssistantModel {
    // MARK: Stato visibile

    var mood: HatMood = .ciao
    /// Frase del cappello, mostrata sotto il disegno.
    var say = "Ciao! Sono MascaMagic. Chiedimi qualcosa sul Mac."
    /// Testo del campo di scrittura.
    var question = ""
    var lastQuestion: String?
    var steps: [AssistantStep] = []
    var stepIndex = 0
    private(set) var isBusy = false
    /// Il lavoro in corso è un ordine dato a voce: chiudendo l'ascolto si ferma.
    @ObservationIgnored private var busyWithVoice = false
    /// Vero mentre MascaMagic ascolta la domanda dal microfono.
    private(set) var isListening = false
    /// Ascolto acceso: parte solo dal tasto «Parla» e resta aperto, anche sopra le altre app,
    /// finché non si ripreme il tasto, si chiude o si saluta («grazie MascaMagic»).
    private(set) var voiceSession = false
    /// Vero mentre esegue da solo le azioni chieste a voce.
    private(set) var isActing = false
    private(set) var hasKey: Bool
    /// Vero mentre si crea la copia personale per un altro Mac.
    private(set) var isPreparingCopy = false
    /// Avviso mostrato nella schermata di attivazione (chiave rifiutata, salvataggio fallito).
    private(set) var activationNote: String?
    var speaksAloud: Bool {
        didSet {
            UserDefaults.standard.set(speaksAloud, forKey: Self.speaksKey)
            if !speaksAloud {
                stopTalking()
            }
        }
    }
    /// Se vero, ogni domanda allega la schermata. Acceso in partenza (scelta di Andrea) e ricordato.
    /// Permesso vero di macOS: la preferenza qui sotto può essere accesa anche se lui manca.
    private(set) var screenAllowed = ScreenGrabber.hasPermission()
    var attachScreen: Bool {
        didSet { UserDefaults.standard.set(attachScreen, forKey: Self.screenKey) }
    }

    var canAsk: Bool { !isBusy && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var currentStep: AssistantStep? { steps.indices.contains(stepIndex) ? steps[stepIndex] : nil }

    // MARK: Interni

    private static let speaksKey = "assistenteLeggeAdAltaVoce"
    private static let screenKey = "assistenteGuardaLoSchermo"
    @ObservationIgnored private var listenStartedAt = Date.distantPast
    /// Ascolti finiti subito e a vuoto, di fila: dopo tre si riprova più di rado, dopo dieci si chiude.
    @ObservationIgnored private var quickEmptyEndings = 0
    @ObservationIgnored private var relistenTask: Task<Void, Never>?
    /// Vero da quando parte la voce a quando finisce o viene interrotta.
    @ObservationIgnored private var isSpeaking = false
    @ObservationIgnored private var currentSpeech = ""
    /// Ciò che MascaMagic ha detto durante l'ascolto in corso: il microfono lo sente dagli altoparlanti.
    @ObservationIgnored private var echo = ""
    /// Da questa parola in poi la voce taceva: ciò che si sente è tutto della persona.
    @ObservationIgnored private var settledWords: Int?
    /// Tutto ciò che il microfono ha capito nell'ascolto in corso, eco compresa.
    @ObservationIgnored private var rawHeard = ""
    /// Le parole della persona nell'ascolto in corso, come mostrate nel campo.
    @ObservationIgnored private var userWords = ""
    /// L'aggiornamento prima conteneva già parole nuove, ma troppo poche per esserne sicuri.
    @ObservationIgnored private var maybeUser = false
    /// La frase in corso ha fatto tacere MascaMagic.
    @ObservationIgnored private var interruptedVoice = false
    /// Sta aspettando la risposta del modello: un ordine nuovo può ancora cambiare tutto.
    @ObservationIgnored private var isThinking = false
    /// L'ordine a cui sta lavorando.
    @ObservationIgnored private var currentOrder = ""
    /// Detto mentre eseguiva: si fa appena finisce la mossa in corso.
    @ObservationIgnored private var pending: String?
    /// L'ordine di prima è stato lasciato a metà per ascoltare quello in attesa.
    @ObservationIgnored private var cutShort = false
    /// Il permesso dello schermo si chiede una volta sola per apertura dell'app: se manca
    /// ancora, le domande dopo partono senza schermata invece di fermarsi di nuovo.
    @ObservationIgnored private var askedScreenPermission = false
    /// L'ultima schermata non è riuscita, anche se macOS dice che il permesso c'è.
    @ObservationIgnored private var captureFailed = false
    @ObservationIgnored private var engine: AssistantEngine?
    @ObservationIgnored private let voice = HatVoice()
    @ObservationIgnored private let ear = HatEar()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Umore «di fondo»: quello dell'ultima risposta, a cui si torna dopo parlato e attese.
    @ObservationIgnored private var baseMood: HatMood = .contento
    @ObservationIgnored private var waitTask: Task<Void, Never>?
    @ObservationIgnored private var greetTask: Task<Void, Never>?
    @ObservationIgnored private var idleTask: Task<Void, Never>?
    /// Finestrella che resta sopra le altre app con il passo in corso.
    @ObservationIgnored private var companion: CompanionPanel?
    /// Apre una schermata di MascaMagic (scansione, converti, cerca): lo imposta `AppModel`.
    @ObservationIgnored var onOpenFeature: ((AssistantFeature) -> Void)?

    /// Quante volte di fila il modello può rivedere lo schermo e proseguire da solo.
    private static let maxRounds = 6
    private static let greetDelay: Duration = .milliseconds(2500)
    private static let idleDelay: Duration = .seconds(90)

    init() {
        // Copia personale: la chiave arriva dentro l'app e va nel Portachiavi al primo avvio.
        if AssistantKeychain.read() == nil, let embedded = PersonalCopy.embeddedKey() {
            AssistantKeychain.save(embedded)
        }
        self.hasKey = AssistantKeychain.read() != nil
        let defaults = UserDefaults.standard
        self.speaksAloud = defaults.object(forKey: Self.speaksKey) as? Bool ?? true
        self.attachScreen = defaults.object(forKey: Self.screenKey) as? Bool ?? true
        voice.onFinish = { [weak self] in self?.voiceFinished() }
        ear.onText = { [weak self] text in self?.heard(text) }
        ear.onEnd = { [weak self] text in self?.listeningEnded(text) }
        ear.onProblem = { [weak self] problem in self?.listeningFailed(problem) }
        greet()
        restartIdleTimer()
        companion = CompanionPanel(model: self)
    }

    // MARK: Umore

    /// Imposta l'umore «di fondo» e lo mostra.
    private func show(_ newMood: HatMood) {
        baseMood = newMood
        mood = newMood
    }

    /// Saluto all'apertura: dopo 2,5 s, se non è successo altro, il cappello torna contento.
    private func greet() {
        baseMood = .contento
        mood = .ciao
        greetTask?.cancel()
        greetTask = Task { [weak self] in
            try? await Task.sleep(for: Self.greetDelay)
            guard !Task.isCancelled, let self, self.mood == .ciao else { return }
            self.mood = self.baseMood
        }
    }

    /// Qualsiasi interazione: sveglia il cappello e riparte il conto del riposo.
    private func markActivity() {
        greetTask?.cancel()
        if mood == .dormo || mood == .ciao { show(.contento) }
        restartIdleTimer()
    }

    private func restartIdleTimer() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            try? await Task.sleep(for: Self.idleDelay)
            guard !Task.isCancelled, let self else { return }
            if !self.isBusy, self.steps.isEmpty, self.mood != .parlo, !self.isListening, !self.voiceSession {
                self.mood = .dormo
            }
        }
    }

    /// Durante l'attesa: penso, dopo 4 s leggo, dopo altri 6 s attesa.
    private func startWaiting(withScreen: Bool) {
        waitTask?.cancel()
        if withScreen {
            mood = .guardo
            return
        }
        mood = .penso
        waitTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self, self.isBusy else { return }
            self.mood = .leggo
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, self.isBusy else { return }
            self.mood = .attesa
        }
    }

    private func stopWaiting() {
        waitTask?.cancel()
        waitTask = nil
    }

    /// La voce ha finito di leggere: il cappello torna all'umore della risposta.
    private func voiceFinished() {
        isSpeaking = false
        if mood == .parlo { mood = baseMood }
        restartIdleTimer()
        autoListen()
        // Le ultime parole della voce arrivano al riconoscimento con un po' di ritardo; da lì in
        // poi parla solo la persona, e può anche ripetere le parole di MascaMagic.
        let speech = currentSpeech
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard let self, !self.isSpeaking, self.currentSpeech == speech,
                  !self.echo.isEmpty, self.settledWords == nil else { return }
            self.settledWords = EchoFilter.wordCount(self.rawHeard)
        }
    }

    /// Fa tacere MascaMagic subito.
    private func stopTalking() {
        voice.stop()
        isSpeaking = false
        if mood == .parlo { mood = baseMood }
    }

    // MARK: Ascolto

    /// Con l'ascolto acceso il microfono resta sempre aperto, anche mentre MascaMagic parla,
    /// ragiona o lavora: la voce della persona ha la precedenza (richiesta di Andrea, 22/12/2026).
    private func autoListen() {
        guard voiceSession, hasKey, !isListening, relistenTask == nil else { return }
        startListening()
    }

    private func startListening() {
        relistenTask?.cancel()
        relistenTask = nil
        isListening = true
        listenStartedAt = Date()
        echo = isSpeaking ? currentSpeech : ""
        settledWords = nil
        rawHeard = ""
        userWords = ""
        maybeUser = false
        interruptedVoice = false
        if !isBusy, !isSpeaking { mood = .ascolto }
        // Aspetta a lungo la prima parola; se non arriva, ricomincia in silenzio.
        ear.start(firstWordWait: 30, pause: 1.2)
    }

    /// Parole sentite man mano: si toglie l'eco della voce di MascaMagic e, se la persona gli
    /// parla sopra, lui tace.
    private func heard(_ text: String) {
        rawHeard = text
        let result = EchoFilter.filter(text, spoken: echo, settled: settledWords)
        if isSpeaking {
            let maybe = !result.words.isEmpty
            guard result.isCertain || (maybe && maybeUser) else {
                maybeUser = maybe
                return
            }
            stopTalking()
            interruptedVoice = true
            settledWords = result.start
            if !isBusy { mood = .ascolto }
        }
        show(heard: result.words)
    }

    /// Mostra le parole nel campo, senza coprire ciò che la persona sta scrivendo a mano.
    private func show(heard words: String) {
        if question.isEmpty || question == userWords { question = words }
        userWords = words
    }

    /// Dopo un ascolto finito a vuoto, si rimette in ascolto dopo un attimo.
    private func relistenSoon() {
        relistenTask?.cancel()
        relistenTask = Task { [weak self] in
            let pause: Duration = (self?.quickEmptyEndings ?? 0) < 3 ? .milliseconds(400) : .seconds(2)
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            self?.relistenTask = nil
            self?.autoListen()
        }
    }

    /// Fine della sessione a voce: «ok grazie», il tasto di chiusura o l'apertura di una schermata.
    private func endVoiceSession() {
        voiceSession = false
        relistenTask?.cancel()
        relistenTask = nil
        ear.cancel()
        isListening = false
        pending = nil
        cutShort = false
        show(heard: "")
        if mood == .ascolto { mood = baseMood }
    }

    /// Chiusura dal tasto, dal riquadro sopra le altre app o uscendo dalla schermata:
    /// si ferma tutto, anche l'ordine a voce ancora in corso.
    func closeVoiceSession() {
        stopTalking()
        guard voiceSession else { return }
        if isBusy, busyWithVoice {
            task?.cancel()
            stopWaiting()
        }
        endVoiceSession()
        mood = baseMood
        restartIdleTimer()
    }

    /// Tasto «Parla»: accende l'ascolto, che resta aperto; premuto di nuovo, lo spegne.
    func toggleListening() {
        if voiceSession {
            closeVoiceSession()
            return
        }
        guard !isBusy else { return }
        markActivity()
        stopTalking()
        question = ""
        quickEmptyEndings = 0
        voiceSession = true
        startListening()
    }

    private func listeningEnded(_ text: String) {
        isListening = false
        if mood == .ascolto { mood = baseMood }
        let words = EchoFilter.filter(text, spoken: echo, settled: settledWords).words
        let interrupted = interruptedVoice || isSpeaking
        show(heard: "")
        if words.isEmpty {
            if !text.isEmpty {
                // Era solo la voce di MascaMagic: il microfono funziona, si riapre subito.
                quickEmptyEndings = 0
                autoListen()
                return
            }
            // Finito subito senza sentire niente: se capita di fila, il riconoscimento non va.
            if Date().timeIntervalSince(listenStartedAt) < 3 { quickEmptyEndings += 1 } else { quickEmptyEndings = 0 }
            if quickEmptyEndings >= 10 {
                endVoiceSession()
                show(.dubbio)
                say = "Non riesco più a sentirti, quindi ho smesso di ascoltare. Premi «Parla» per riprovare."
                return
            }
            relistenSoon()
            return
        }
        quickEmptyEndings = 0
        if isSpeaking { stopTalking() }
        // Qualunque cosa faccia adesso, il microfono si riapre subito per la frase dopo.
        defer { autoListen() }
        if isBusy {
            interject(words)
        } else if interrupted, QuickCommand.isStop(words, working: false) {
            // Voleva solo farlo tacere: resta in ascolto.
            markActivity()
        } else {
            obey(words)
        }
    }

    /// Frase detta mentre MascaMagic ragiona o lavora: non si perde mai.
    private func interject(_ text: String) {
        if QuickCommand.isStop(text) {
            pending = nil
            cutShort = false
            task?.cancel()
            stopWaiting()
            show(.contento)
            say = "Va bene, mi fermo. Dimmi pure."
            return
        }
        if QuickCommand.isGoodbye(text, waiting: true) {
            task?.cancel()
            stopWaiting()
            sayGoodbye("Prego!")
            return
        }
        // «Ok», «grazie»: non cambiano il lavoro in corso.
        if QuickCommand.isStepDone(text) || QuickCommand.isThanks(text) { return }
        // Un lavoro già fermato («aspetta») non va ripreso: conta solo l'ordine nuovo.
        if isThinking, let current = task, !current.isCancelled {
            // Non ha ancora agito: si ricomincia tenendo conto di tutte e due le frasi.
            let before = currentOrder
            restart(
                "Stavi lavorando a questo ordine: «\(before)». Prima che finissi ho aggiunto: «\(text)». Se l'aggiunta corregge, sostituisce o annulla l'ordine, fai solo quello che dice l'aggiunta. Se è una cosa in più, fai la parte dell'ordine non ancora eseguita e poi l'aggiunta.",
                order: before + ". Poi: " + text,
                said: text
            )
        } else {
            pending = pending.map { $0 + ". " + text } ?? text
            guard let old = task, old.isCancelled else { return }
            // Il lavoro fermato non passerà da solo a questa frase: ci si pensa qui.
            task = Task { [weak self] in
                await old.value
                self?.takePending()
            }
        }
    }

    /// Butta via la richiesta in corso e ne fa partire un'altra, quando la prima è finita davvero.
    private func restart(_ prompt: String, order: String, said: String) {
        let old = task
        old?.cancel()
        lastQuestion = said
        isThinking = false
        let screen = attachScreen && ScreenGrabber.hasPermission()
        task = Task { [weak self] in
            // La cronologia si modifica solo in coda: prima si lascia finire la richiesta vecchia.
            await old?.value
            guard let self, !Task.isCancelled else { return }
            self.isBusy = true
            self.busyWithVoice = true
            self.currentOrder = order
            self.startWaiting(withScreen: false)
            await self.run(prompt, withScreen: screen, spoken: true)
            self.takePending()
        }
    }

    /// Finito un lavoro, passa a ciò che è stato detto nel frattempo.
    private func takePending() {
        guard !Task.isCancelled, !isBusy, let text = pending else { return }
        pending = nil
        let wasCut = cutShort
        cutShort = false
        guard wasCut else {
            obey(text)
            return
        }
        lastQuestion = text
        let before = currentOrder
        submit(
            "L'ordine «\(before)» è rimasto a metà perché ho detto: «\(text)». Se questo lo corregge, lo sostituisce o lo annulla, fai solo questo; altrimenti finisci prima quello che manca e poi fai questo.",
            withScreen: attachScreen && ScreenGrabber.hasPermission(),
            spoken: true,
            order: before + ". Poi: " + text
        )
    }

    /// Esegue una frase detta a voce quando MascaMagic è libero.
    private func obey(_ text: String) {
        // Con un passo in corso «ok fatto» fa proseguire; chiude solo un congedo esplicito.
        let waiting = !steps.isEmpty
        if waiting, QuickCommand.isStepDone(text) {
            nextStep()
            return
        }
        if QuickCommand.isGoodbye(text, waiting: waiting) {
            sayGoodbye("Prego!")
            return
        }
        if waiting, QuickCommand.isThanks(text) {
            say = "Prego! Dimmi «fatto» quando hai finito il passo."
            speakIfNeeded(say)
            return
        }
        lastQuestion = text
        markActivity()
        // Gli ordini semplici partono subito, senza aspettare il modello.
        if let quick = QuickCommand.parse(text, apps: appNames, afterNewMail: mailJustOpened) {
            runQuick(text, quick)
            return
        }
        // A voce non ci si ferma per il permesso dello schermo: se manca, si va senza schermata.
        submit(text, withScreen: attachScreen && ScreenGrabber.hasPermission(), spoken: true)
    }

    /// Nomi delle app installate, letti una volta sola.
    @ObservationIgnored private lazy var appNames: [String] = {
        let value = MacFactsCollector.collect().facts.first { $0.label == "App installate" }?.value ?? ""
        return value.components(separatedBy: ", ").filter { !$0.isEmpty }
    }()

    /// Vero subito dopo aver aperto un nuovo messaggio di posta: il prossimo testo va nel corpo.
    @ObservationIgnored private var mailJustOpened = false

    /// Ordine capito dall'app stessa: si esegue subito e lo si annota nella conversazione.
    private func runQuick(_ text: String, _ reply: AssistantReply) {
        isBusy = true
        busyWithVoice = true
        currentOrder = text
        companion?.rearm()
        task = Task { [weak self] in
            guard let self else { return }
            _ = await self.handleSpoken(reply)
            if !Task.isCancelled { await self.makeEngine()?.record(spoken: text, reply: reply) }
            self.isBusy = false
            self.restartIdleTimer()
            self.autoListen()
            self.takePending()
        }
    }

    private func sayGoodbye(_ words: String) {
        endVoiceSession()
        steps = []
        stepIndex = 0
        show(.grazie)
        say = words
        speakIfNeeded(words)
        companion?.close(bringAppFront: false)
    }

    private func listeningFailed(_ problem: HatEar.Problem) {
        endVoiceSession()
        mood = baseMood
        question = ""
        show(.scusa)
        steps = []
        stepIndex = 0
        switch problem {
        case .microphoneDenied:
            say = "Per ascoltarti mi serve il microfono. Ti ho aperto le Impostazioni: accendi l'interruttore accanto a MascaMagic, poi premi di nuovo «Parla»."
            Self.openPrivacy("Privacy_Microphone")
        case .speechDenied:
            say = "Per capire le parole mi serve il permesso «Riconoscimento vocale». Ti ho aperto le Impostazioni: accendi l'interruttore accanto a MascaMagic, poi premi di nuovo «Parla»."
            Self.openPrivacy("Privacy_SpeechRecognition")
        case .unavailable:
            say = "Su questo Mac adesso non riesco ad ascoltare: non trovo il microfono o il riconoscimento della voce in italiano. Scrivimi la domanda."
        case .failed:
            say = "Non sono riuscito ad accendere il microfono. Riprova, oppure scrivimi la domanda."
        }
    }

    private static func openPrivacy(_ anchor: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Domande

    /// Invia la domanda scritta nel campo.
    func ask() {
        guard canAsk else { return }
        markActivity()
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        var wantsScreen = attachScreen
        if wantsScreen && !ScreenGrabber.hasPermission() && askedScreenPermission {
            wantsScreen = false
        }

        if wantsScreen && !ScreenGrabber.hasPermission() {
            explainScreenPermission()
            lastQuestion = text
            return
        }
        question = ""
        lastQuestion = text
        submit(text, withScreen: wantsScreen)
    }

    /// Tasto «Schermo»: se è acceso ma manca il permesso di macOS, lo chiede invece di spegnersi.
    func toggleScreen() {
        refreshScreenPermission()
        // Se il permesso è già stato chiesto e non serve più, si può comunque spegnere.
        if attachScreen, screenAllowed || askedScreenPermission {
            attachScreen = false
            return
        }
        attachScreen = true
        if !screenAllowed { explainScreenPermission() }
    }

    /// Rilegge il permesso vero: può cambiare mentre l'app è aperta o con una versione nuova.
    func refreshScreenPermission() {
        screenAllowed = ScreenGrabber.hasPermission() && !captureFailed
    }

    /// Schermata per il modello; tiene conto se macOS la nega pur dicendo che il permesso c'è.
    private func captureScreen() async -> Data? {
        let image = await ScreenGrabber.captureJPEG()
        captureFailed = image == nil
        refreshScreenPermission()
        return image
    }

    /// Dice che manca il permesso, apre il pannello giusto e spiega i passi.
    private func explainScreenPermission() {
        show(.scusa)
        let restart = AssistantStep(
            id: 2,
            text: "Chiudi MascaMagic e riaprilo.",
            detail: "Il permesso vale dalla prossima apertura. Intanto posso fare tutto quello che non richiede di guardare lo schermo."
        )
        if askedScreenPermission {
            // Già chiesto da quando l'app è aperta: richiederlo cancellerebbe quello appena dato.
            say = "macOS non mi lascia ancora vedere lo schermo. Se hai già acceso l'interruttore, chiudimi e riaprimi."
            steps = [AssistantStep(id: 1, text: restart.text, detail: restart.detail)]
            ScreenGrabber.openSettings()
        } else {
            askedScreenPermission = true
            ScreenGrabber.requestPermission()
            say = "Per guardare lo schermo mi serve il permesso di macOS, da ridare a ogni versione nuova."
            // La spiegazione va nel riquadro dei passi, dove c'è spazio e si legge per intero.
            steps = [
                AssistantStep(
                    id: 1,
                    text: "Nella finestra delle Impostazioni che ti ho aperto, accendi l'interruttore accanto a MascaMagic.",
                    detail: "È l'elenco «Registrazione schermo e audio di sistema». Se MascaMagic non c'è ancora, premi il tasto + sotto l'elenco e sceglilo da Applicazioni."
                ),
                restart,
            ]
        }
        stepIndex = 0
        speakIfNeeded(say + " " + steps[0].text)
    }

    /// Passa al passo successivo; dopo l'ultimo il cappello festeggia.
    func nextStep() {
        guard !isBusy, !steps.isEmpty else { return }
        markActivity()
        if stepIndex + 1 < steps.count {
            stepIndex += 1
            show(.contento)
            speakIfNeeded(steps[stepIndex].text)
        } else {
            show(.fatto)
            say = "Fatto! Bravo."
            steps = []
            stepIndex = 0
            speakIfNeeded(say)
        }
        autoListen()
    }

    /// Chiede al cappello di spiegare di nuovo il passo corrente.
    func notUnderstood() {
        guard !isBusy, !steps.isEmpty else { return }
        markActivity()
        submit("Non ho capito il passo \(stepIndex + 1): spiegamelo in un altro modo, più semplice.", withScreen: false)
    }

    func newConversation() {
        task?.cancel()
        task = nil
        stopWaiting()
        stopTalking()
        let wasListening = voiceSession
        endVoiceSession()
        quickEmptyEndings = 0
        let current = engine
        engine = nil
        if let current { Task { await current.reset() } }
        isBusy = false
        greet()
        restartIdleTimer()
        say = "Ciao! Sono MascaMagic. Chiedimi qualcosa sul Mac."
        question = ""
        lastQuestion = nil
        steps = []
        stepIndex = 0
        // Una nuova domanda non spegne l'ascolto: lo fa solo chi l'ha acceso.
        if wasListening {
            markActivity()
            voiceSession = true
            startListening()
        }
    }

    private func submit(_ text: String, withScreen: Bool, spoken: Bool = false, order: String? = nil) {
        guard !isBusy else { return }
        isBusy = true
        currentOrder = order ?? text
        busyWithVoice = spoken
        voice.warmUp()
        companion?.rearm()
        startWaiting(withScreen: withScreen)
        task = Task { [weak self] in
            await self?.run(text, withScreen: withScreen, spoken: spoken)
            self?.takePending()
        }
    }

    private func run(_ text: String, withScreen: Bool, spoken: Bool) async {
        isThinking = true
        defer {
            isBusy = false
            // Se è stata sostituita, è quella nuova a dire se si sta pensando.
            isThinking = false
            stopWaiting()
            restartIdleTimer()
            autoListen()
        }
        guard let engine = makeEngine() else {
            showActivation(nil)
            return
        }
        var screenshot: Data?
        // A voce il primo giro parte senza schermata, per fare prima: se serve, il modello la chiede.
        if withScreen, !spoken { screenshot = await captureScreen() }
        if Task.isCancelled { return }
        do {
            var reply = try await engine.ask(text, screenshotJPEG: screenshot, spoken: spoken)
            // Se la persona sta parlando, prima si sente cosa dice: può cambiare tutto.
            await waitForUser()
            if Task.isCancelled { return }
            isThinking = false
            stopWaiting()
            if spoken {
                // Lavori in più mosse: dopo ogni giro il modello rivede lo schermo e prosegue.
                var rounds = 0
                var triedBlind = false
                while await handleSpoken(reply), rounds < Self.maxRounds, voiceSession, !Task.isCancelled {
                    // Detto mentre eseguiva: ha la precedenza sul resto del lavoro.
                    if pending != nil {
                        cutShort = true
                        return
                    }
                    rounds += 1
                    isThinking = true
                    if !reply.steps.isEmpty { try? await Task.sleep(for: .milliseconds(900)) }
                    let after = withScreen ? await captureScreen() : nil
                    if Task.isCancelled { return }
                    let wantedToSee = after == nil && reply.steps.isEmpty
                    if wantedToSee, triedBlind {
                        // Senza vedere non si può proprio: si dice cosa manca e ci si ferma.
                        refreshScreenPermission()
                        if attachScreen, !screenAllowed {
                            explainScreenPermission()
                        } else {
                            show(.scusa)
                            say = "Per questo devo vedere lo schermo. Accendi «Schermo» in MascaMagic."
                            speakIfNeeded(say)
                        }
                        return
                    }
                    if wantedToSee { triedBlind = true }
                    reply = try await engine.ask(
                        wantedToSee
                            ? "La schermata non è disponibile. Fallo senza vederla, con le azioni che hai (tasto, clic per nome, app). Solo se è davvero impossibile senza vedere, rispondi di nuovo senza passi e con \"continua\": true."
                            : after == nil
                            ? "Fatto. Prosegui con le prossime azioni, oppure rispondi con una frase breve e nessun passo se il lavoro è finito."
                            : "Fatto. Questo è lo schermo adesso: prosegui con le prossime azioni, oppure rispondi con una frase breve e nessun passo se il lavoro è finito.",
                        screenshotJPEG: after,
                        spoken: true
                    )
                    await waitForUser()
                    if Task.isCancelled { return }
                    isThinking = false
                }
                return
            }
            show(reply.mood)
            say = reply.say
            steps = reply.steps
            stepIndex = 0
            var spoken = reply.say
            if let first = reply.steps.first { spoken += " " + first.text }
            speakIfNeeded(spoken)
        } catch {
            if Task.isCancelled { return }
            handle(error)
        }
    }

    /// Aspetta che la persona finisca la frase che sta dicendo, per non agire o parlarle sopra.
    private func waitForUser() async {
        for _ in 0..<80 where isListening && !userWords.isEmpty && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Risposta a un ordine dato a voce: le azioni si eseguono subito, senza tasti.
    /// Vero se le azioni sono riuscite e il modello vuole rivedere lo schermo per proseguire.
    private func handleSpoken(_ reply: AssistantReply) async -> Bool {
        // Il modello può proporre di chiudere, ma vale solo se la persona ha salutato davvero.
        if reply.done, QuickCommand.allowsClosing(lastQuestion ?? "") {
            sayGoodbye(reply.say.isEmpty ? "Prego!" : reply.say)
            return false
        }
        if reply.steps.isEmpty && reply.continues {
            // Prima di agire vuole vedere lo schermo.
            return true
        }
        if reply.say.isEmpty && reply.steps.isEmpty {
            // Non era per lui (rumore, parole dette ad altri): fa finta di niente.
            mood = baseMood
            return false
        }
        show(reply.mood)
        if !reply.say.isEmpty { say = reply.say }
        let actions = reply.steps.compactMap(\.action)
        if !reply.steps.isEmpty, actions.count == reply.steps.count {
            steps = []
            stepIndex = 0
            speakIfNeeded(reply.say)
            isActing = true
            let done = await performAll(actions)
            isActing = false
            // Fermato a metà da un «aspetta»: non si prosegue e non si dice altro.
            if Task.isCancelled { return false }
            return done && reply.continues
        } else {
            // Una spiegazione a passi: si mostra come sempre.
            steps = reply.steps
            stepIndex = 0
            var spoken = reply.say
            if let first = reply.steps.first { spoken += " " + first.text }
            speakIfNeeded(spoken)
            return false
        }
    }

    /// Esegue le azioni una dopo l'altra, aspettando che l'app aperta sia davanti.
    @discardableResult
    private func performAll(_ actions: [AssistantAction]) async -> Bool {
        for action in actions {
            // Ascolto chiuso a metà lavoro: non si fa altro.
            if Task.isCancelled { return false }
            if action.controlsOtherApps {
                guard HatHands.hasAccess() else {
                    explainHandsPermission()
                    return false
                }
                if !HatHands.otherAppIsFront {
                    // «Chiudi la finestra» detto da qui vale per l'app dietro, mai per MascaMagic.
                    if case let .pressKey(key) = action, key.actsOnWindow {
                        _ = await HatHands.bringAppBehindToFront()
                    } else {
                        await HatHands.waitForOtherApp(seconds: 2)
                    }
                }
                guard HatHands.otherAppIsFront else {
                    show(.dubbio)
                    say = "Dimmi prima in quale app devo lavorare, per esempio «apri Mail»."
                    speakIfNeeded(say)
                    return false
                }
            }
            switch action {
            case let .typeText(text, inMainText):
                if inMainText, HatHands.focusMainTextArea() {
                    try? await Task.sleep(for: .milliseconds(300))
                }
                await HatHands.type(text)
                mailJustOpened = false
            case let .pressKey(key):
                HatHands.press(key)
                try? await Task.sleep(for: .milliseconds(250))
            case let .click(name, x, y, double):
                guard await click(name: name, x: x, y: y, double: double) else { return false }
            case .openFeature:
                perform(action)
                return false
            default:
                guard open(action) else { return false }
                if case .newMail = action { mailJustOpened = true } else { mailJustOpened = false }
                await HatHands.waitForOtherApp(seconds: 3)
                try? await Task.sleep(for: .milliseconds(900))
            }
        }
        return true
    }

    /// Clic su ciò che ha quel nome (cercato nell'app davanti) o sul punto dato in millesimi.
    private func click(name: String, x: Double?, y: Double?, double: Bool) async -> Bool {
        // Inviare, eliminare, pagare: solo se la persona l'ha appena chiesto con parole sue.
        if AssistantReply.servePermesso(perPremere: name, richiesta: lastQuestion ?? "") {
            show(.attenzione)
            say = "Vuoi che prema «\(name)»? Dimmelo tu e lo faccio."
            speakIfNeeded(say)
            return false
        }
        var guess: CGPoint?
        if let x, let y { guess = HatHands.screenPoint(xPerMille: x, yPerMille: y) }
        guard let point = HatHands.locate(named: name, near: guess) ?? guess else {
            show(.scusa)
            say = "Non trovo «\(name)» sullo schermo."
            speakIfNeeded(say)
            return false
        }
        // Se il punto è sotto il riquadro di MascaMagic, lo si toglie di mezzo per un attimo.
        let covered = companion?.covers(point) ?? false
        if covered {
            companion?.hide()
            try? await Task.sleep(for: .milliseconds(150))
        }
        HatHands.click(at: point, double: double)
        try? await Task.sleep(for: .milliseconds(450))
        if covered { companion?.reshow() }
        return true
    }

    private func explainHandsPermission() {
        HatHands.requestAccess()
        show(.scusa)
        say = "Per scrivere e premere i tasti al posto tuo mi serve il permesso «Accessibilità»."
        steps = [
            AssistantStep(
                id: 1,
                text: "Nella finestra delle Impostazioni che ti ho aperto, accendi l'interruttore accanto a MascaMagic.",
                detail: "È l'elenco «Accessibilità». Se MascaMagic non c'è, premi il tasto + sotto l'elenco e sceglilo da Applicazioni."
            ),
            AssistantStep(
                id: 2,
                text: "Poi dimmi di nuovo cosa devo scrivere.",
                detail: "Se non funziona subito, chiudi MascaMagic e riaprilo."
            ),
        ]
        stepIndex = 0
        speakIfNeeded(say + " " + steps[0].text)
    }

    private func handle(_ error: any Error) {
        let message = (error as? AssistantError)?.errorDescription ?? error.localizedDescription
        if let assistantError = error as? AssistantError, case .network = assistantError {
            show(.senzaRete)
        } else {
            show(.scusa)
        }
        say = message
        steps = []
        stepIndex = 0
        if let assistantError = error as? AssistantError {
            switch assistantError {
            case .missingKey, .invalidKey:
                showActivation(message)
                return
            default: break
            }
        }
        speakIfNeeded(message)
    }

    private func showActivation(_ note: String?) {
        engine = nil
        hasKey = false
        activationNote = note
    }

    private func makeEngine() -> AssistantEngine? {
        if let engine { return engine }
        guard let key = AssistantKeychain.read() else { return nil }
        let created = AssistantEngine(
            apiKey: key,
            facts: MacFactsCollector.collect(),
            transport: URLSessionAssistantTransport()
        )
        engine = created
        return created
    }

    // MARK: Azioni dei passi

    func perform(_ action: AssistantAction) {
        switch action {
        case .typeText, .pressKey, .click:
            // Dal tasto di un passo: si esegue come a voce, con gli stessi controlli.
            Task { [weak self] in await self?.performAll([action]) }
            return
        case let .openFeature(feature):
            // Si resta dentro l'app: niente finestrella, e la spiegazione è finita.
            endVoiceSession()
            companion?.close(bringAppFront: true)
            steps = []
            stepIndex = 0
            show(.contento)
            markActivity()
            stopTalking()
            onOpenFeature?(feature)
            return
        default:
            break
        }
        guard open(action) else { return }
        show(.occhiolino)
        markActivity()
        companion?.rearm()
    }

    /// Apre la cosa indicata; falso (con la frase di scuse) se non la trova.
    private func open(_ action: AssistantAction) -> Bool {
        switch action {
        case let .openSettings(pane):
            if let url = AssistantSettingsPanes.url(for: pane) {
                NSWorkspace.shared.open(url)
            } else {
                notFound("quel pannello delle Impostazioni")
                return false
            }
        case let .openApp(name):
            guard let url = appURL(named: name) else {
                notFound("l'app «\(name)»")
                return false
            }
            NSWorkspace.shared.open(url)
        case let .openFolder(folder):
            guard let url = folderURL(folder) else {
                notFound("quella cartella")
                return false
            }
            NSWorkspace.shared.open(url)
        case let .openWebPage(url):
            NSWorkspace.shared.open(url)
        case let .newMail(to, subject, body):
            guard let url = HatHands.mailURL(to: to, subject: subject, body: body) else {
                notFound("un nuovo messaggio di posta")
                return false
            }
            NSWorkspace.shared.open(url)
        case .openFeature, .typeText, .pressKey, .click:
            return false
        }
        return true
    }

    private func notFound(_ what: String) {
        show(.scusa)
        say = "Non riesco ad aprire \(what). Provaci tu, seguendo il passo."
    }

    private func appURL(named name: String) -> URL? {
        let base = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities"]
        for folder in folders {
            let url = URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(base + ".app")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private func folderURL(_ folder: AssistantFolder) -> URL? {
        switch folder {
        case .download: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        case .documenti: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        case .scrivania: FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        case .immagini: FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        case .applicazioni: FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        }
    }

    // MARK: Chiave

    @discardableResult
    func saveKey(_ key: String) -> Bool {
        guard AssistantKeychain.save(key) else {
            activationNote = "Non sono riuscito a salvare la chiave. Controlla di averla incollata per intero."
            return false
        }
        engine = nil
        hasKey = true
        activationNote = nil
        show(.contento)
        say = "Ciao! Sono MascaMagic. Chiedimi qualcosa sul Mac."
        return true
    }

    func removeKey() {
        AssistantKeychain.delete()
        engine = nil
        hasKey = false
        activationNote = nil
    }

    // MARK: Voce

    /// Porta alle impostazioni dove si scarica una voce italiana migliore, e spiega i passi.
    func openVoiceSettings() {
        if BundledVoice.isAvailable {
            Self.inform("MascaMagic ha già la sua voce", "Questa copia dell'app usa la voce propria di MascaMagic: non serve scaricare niente.")
            return
        }
        if let url = AssistantSettingsPanes.url(for: "accessibilita") {
            NSWorkspace.shared.open(url)
        }
        Self.inform(
            HatVoice.hasGoodItalianVoice ? "Una voce buona c'è già" : "Come avere una voce migliore",
            "In Accessibilità apri «Contenuto vocale», poi «Voce di sistema» e «Gestisci voci…». Sotto Italiano scarica una voce con scritto «ottimizzata» o «premium». Da quel momento MascaMagic usa da solo la migliore che trova."
        )
    }

    // MARK: Copia per un altro Mac

    /// Crea «MascaMagic-personale.dmg» con dentro la chiave: sull'altro Mac il cappello è già attivo.
    func preparePersonalCopy() {
        guard !isPreparingCopy else { return }
        guard let key = AssistantKeychain.read() else {
            Self.inform(
                "Prima attiva MascaMagic su questo Mac",
                "Apri «Chiedi a MascaMagic», incolla la chiave e poi riprova."
            )
            return
        }
        let panel = NSSavePanel()
        panel.title = "Copia per un altro Mac"
        panel.message = "La copia contiene la tua chiave: tienila per te e non pubblicarla."
        panel.nameFieldStringValue = "MascaMagic-personale.dmg"
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        isPreparingCopy = true
        Task { [weak self] in
            let failure = await PersonalCopy.build(key: key, to: destination)
            self?.isPreparingCopy = false
            if let failure {
                Self.inform("La copia non è riuscita", failure)
            } else {
                NSWorkspace.shared.activateFileViewerSelecting([destination])
                Self.inform(
                    "Copia pronta",
                    "Mettila su una chiavetta USB e aprila sull'altro Mac: trascina MascaMagic in Applicazioni e l'assistente è già attivo. Contiene la tua chiave: non mandarla per posta e non pubblicarla."
                )
            }
        }
    }

    private static func inform(_ title: String, _ text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "Va bene")
        alert.runModal()
    }

    private func speakIfNeeded(_ text: String) {
        // Mai parlare sopra la persona: la frase resta scritta.
        guard speaksAloud, !(isListening && !userWords.isEmpty), voice.speak(text) else { return }
        isSpeaking = true
        currentSpeech = text
        mood = .parlo
        if isListening {
            echo += " " + text
            settledWords = nil
            maybeUser = false
        }
    }
}
