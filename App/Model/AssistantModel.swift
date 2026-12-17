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
    /// Vero mentre MascaMagic ascolta la domanda dal microfono.
    private(set) var isListening = false
    private(set) var hasKey: Bool
    /// Vero mentre si crea la copia personale per un altro Mac.
    private(set) var isPreparingCopy = false
    /// Avviso mostrato nella schermata di attivazione (chiave rifiutata, salvataggio fallito).
    private(set) var activationNote: String?
    var speaksAloud: Bool {
        didSet {
            UserDefaults.standard.set(speaksAloud, forKey: Self.speaksKey)
            if !speaksAloud {
                voice.stop()
                if mood == .parlo { mood = baseMood }
            }
        }
    }
    /// Se vero, ogni domanda allega la schermata. Acceso in partenza (scelta di Andrea) e ricordato.
    var attachScreen: Bool {
        didSet { UserDefaults.standard.set(attachScreen, forKey: Self.screenKey) }
    }

    /// Se vero, MascaMagic ascolta da solo: quando si apre la schermata e dopo ogni risposta
    /// senza passi. Acceso in partenza (scelta di Andrea) e ricordato.
    var listensByItself: Bool {
        didSet {
            UserDefaults.standard.set(listensByItself, forKey: Self.listensKey)
            if listensByItself {
                autoListen()
            } else if isListening {
                ear.cancel()
                isListening = false
                if mood == .ascolto { mood = baseMood }
            }
        }
    }

    var canAsk: Bool { !isBusy && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var currentStep: AssistantStep? { steps.indices.contains(stepIndex) ? steps[stepIndex] : nil }

    // MARK: Interni

    private static let speaksKey = "assistenteLeggeAdAltaVoce"
    private static let screenKey = "assistenteGuardaLoSchermo"
    private static let listensKey = "assistenteAscoltaDaSolo"
    /// Vero mentre la schermata dell'assistente è quella in vista.
    @ObservationIgnored private var isOnScreen = false
    /// L'ascolto in corso è partito da solo: se non sente niente finisce in silenzio.
    @ObservationIgnored private var listeningIsAutomatic = false
    /// Un problema del microfono si spiega una volta sola quando l'ascolto parte da solo.
    @ObservationIgnored private var reportedEarProblem = false
    /// Il permesso dello schermo si chiede una volta sola per apertura dell'app: se manca
    /// ancora, le domande dopo partono senza schermata invece di fermarsi di nuovo.
    @ObservationIgnored private var askedScreenPermission = false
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
        self.listensByItself = defaults.object(forKey: Self.listensKey) as? Bool ?? true
        voice.onFinish = { [weak self] in self?.voiceFinished() }
        ear.onText = { [weak self] text in self?.question = text }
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
            if !self.isBusy, self.steps.isEmpty, self.mood != .parlo {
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
        if mood == .parlo { mood = baseMood }
        restartIdleTimer()
        autoListen()
    }

    // MARK: Ascolto

    /// La schermata dell'assistente è comparsa: se il microfono è acceso, si mette in ascolto.
    func screenAppeared() {
        isOnScreen = true
        autoListen()
    }

    func screenDisappeared() {
        isOnScreen = false
        guard isListening else { return }
        ear.cancel()
        isListening = false
        if mood == .ascolto { mood = baseMood }
    }

    /// Ascolto che parte da solo: solo con la schermata in vista, niente in corso e nessun
    /// passo da seguire (lì si usano i tasti).
    private func autoListen() {
        guard listensByItself, isOnScreen, hasKey, NSApp.isActive,
              !isBusy, !isListening, steps.isEmpty, mood != .parlo,
              question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        startListening(automatic: true)
    }

    private func startListening(automatic: Bool) {
        listeningIsAutomatic = automatic
        isListening = true
        mood = .ascolto
        ear.start()
    }

    /// Tasto «Parla»: comincia ad ascoltare; premuto di nuovo, manda quello che ha capito.
    func toggleListening() {
        if isListening {
            ear.stop()
            return
        }
        guard !isBusy else { return }
        markActivity()
        voice.stop()
        question = ""
        startListening(automatic: false)
    }

    private func listeningEnded(_ text: String) {
        isListening = false
        mood = baseMood
        if text.isEmpty {
            if listeningIsAutomatic { return }
            question = ""
            show(.dubbio)
            say = "Non ho sentito niente. Premi «Parla» e riprova, oppure scrivi la domanda."
            return
        }
        question = text
        ask()
    }

    private func listeningFailed(_ problem: HatEar.Problem) {
        isListening = false
        mood = baseMood
        if listeningIsAutomatic {
            // Partito da solo: lo si spiega una volta, poi si resta zitti finché non si preme «Parla».
            if reportedEarProblem || !steps.isEmpty { return }
            reportedEarProblem = true
        }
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
            askedScreenPermission = true
            ScreenGrabber.requestPermission()
            show(.scusa)
            say = "Per guardare lo schermo mi serve il tuo permesso."
            // La spiegazione va nel riquadro dei passi, dove c'è spazio e si legge per intero.
            steps = [
                AssistantStep(
                    id: 1,
                    text: "Nella finestra delle Impostazioni che ti ho aperto, accendi l'interruttore accanto a MascaMagic.",
                    detail: "È l'elenco «Registrazione schermo e audio di sistema». Se MascaMagic non c'è ancora, premi il tasto + sotto l'elenco e sceglilo da Applicazioni."
                ),
                AssistantStep(
                    id: 2,
                    text: "Chiudi MascaMagic e riaprilo.",
                    detail: "Il permesso vale dalla prossima apertura. Se invece hai fretta, premi di nuovo «Chiedi»: per questa volta rispondo senza guardare lo schermo."
                ),
            ]
            stepIndex = 0
            lastQuestion = text
            speakIfNeeded(say + " " + steps[0].text)
            return
        }
        question = ""
        lastQuestion = text
        submit(text, withScreen: wantsScreen)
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
            if mood != .parlo { autoListen() }
        }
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
        voice.stop()
        ear.cancel()
        isListening = false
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
    }

    private func submit(_ text: String, withScreen: Bool) {
        guard !isBusy else { return }
        isBusy = true
        voice.warmUp()
        companion?.rearm()
        startWaiting(withScreen: withScreen)
        task = Task { [weak self] in
            await self?.run(text, withScreen: withScreen)
        }
    }

    private func run(_ text: String, withScreen: Bool) async {
        defer {
            isBusy = false
            stopWaiting()
            restartIdleTimer()
            // Se la risposta non viene letta ad alta voce, l'ascolto riparte subito.
            if mood != .parlo { autoListen() }
        }
        guard let engine = makeEngine() else {
            showActivation(nil)
            return
        }
        var screenshot: Data?
        if withScreen { screenshot = await ScreenGrabber.captureJPEG() }
        if Task.isCancelled { return }
        do {
            let reply = try await engine.ask(text, screenshotJPEG: screenshot)
            if Task.isCancelled { return }
            stopWaiting()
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
        case let .openSettings(pane):
            if let url = AssistantSettingsPanes.url(for: pane) {
                NSWorkspace.shared.open(url)
            } else {
                notFound("quel pannello delle Impostazioni")
                return
            }
        case let .openApp(name):
            guard let url = appURL(named: name) else {
                notFound("l'app «\(name)»")
                return
            }
            NSWorkspace.shared.open(url)
        case let .openFolder(folder):
            guard let url = folderURL(folder) else {
                notFound("quella cartella")
                return
            }
            NSWorkspace.shared.open(url)
        case let .openWebPage(url):
            NSWorkspace.shared.open(url)
        case let .openFeature(feature):
            // Si resta dentro l'app: niente finestrella, e la spiegazione è finita.
            steps = []
            stepIndex = 0
            show(.contento)
            markActivity()
            voice.stop()
            onOpenFeature?(feature)
            return
        }
        show(.occhiolino)
        markActivity()
        companion?.rearm()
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
        if speaksAloud, voice.speak(text) { mood = .parlo }
    }
}
