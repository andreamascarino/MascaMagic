import AppKit
import MascaMagicCore
import Observation
import UniformTypeIdentifiers

/// Stato dell'interfaccia: elenco scanner, impostazioni, pagine acquisite, anteprime, salvataggio
/// e modalità diagnostica.
@MainActor
@Observable
final class AppModel {
    // MARK: Scoperta

    private(set) var entries: [ScannerEntry] = []
    /// Voce selezionata. Si cambia solo con `chooseEntry` (scelta dell'utente) o dalla selezione automatica.
    private(set) var selectedEntryID: ScannerEntry.ID?
    private(set) var capabilities: ScannerCapabilities?
    /// Diventa vero se dopo `searchTimeout` non è comparso nessuno scanner: l'interfaccia mostra lo stato vuoto.
    private(set) var searchTimedOut = false

    // MARK: Impostazioni e documento

    var settings: ScanSettings {
        didSet {
            guard settings != oldValue else { return }
            preferences.saveSettings(settings)
            if settings.colorMode != oldValue.colorMode { refreshAllPreviews() }
        }
    }

    /// «Opzioni avanzate», ricordate tra un avvio e l'altro.
    var advanced: AdvancedOptions {
        didSet {
            guard advanced != oldValue else { return }
            preferences.saveAdvancedOptions(advanced)
            if advanced.corrections != oldValue.corrections {
                // Vale anche per le pagine già in lista: cambia la loro forma, quindi il testo va riletto.
                for index in pages.indices {
                    pages[index].corrections = advanced.corrections
                    readText(of: pages[index])
                }
                refreshAllPreviews()
            } else if advanced.pureBlack != oldValue.pureBlack, settings.colorMode != .color {
                refreshAllPreviews()
            }
        }
    }

    /// Opzioni avanzate valide per lo scanner e la sorgente in uso.
    var usableAdvanced: AdvancedOptions { advanced.adapted(to: capabilities, source: settings.source) }

    /// Tutto ciò che serve per scansionare e salvare: scelte dell'utente, automatismi, opzioni avanzate.
    private var outputSettings: ScanSettings { settings.applying(usableAdvanced) }

    /// Pagine del documento corrente, così come le ha consegnate il motore (Brother: sempre a colori).
    private(set) var pages: [ScannedPage] = []
    /// Anteprime già convertite nel modo colore scelto e ridotte per lo schermo.
    private(set) var previews: [ScannedPage.ID: CGImage] = [:]
    /// Pagina mostrata in grande nell'anteprima.
    var selectedPageID: ScannedPage.ID?
    /// Pagine con la spunta: sono quelle che finiscono nel file al salvataggio. Le nuove arrivano spuntate.
    private(set) var checkedPageIDs: Set<ScannedPage.ID> = []
    /// Pagine a cui sembra mancare la stampa in alto: lo scanner non ha letto l'inizio del foglio.
    private var cutPageIDs: Set<ScannedPage.ID> = []
    /// Avviso per la riga di stato, per la pagina mostrata in grande.
    var cutPageWarning: String? {
        guard let page = pages.first(where: { $0.id == selectedPageID }) ?? pages.last, cutPageIDs.contains(page.id) else { return nil }
        return page.fromFeeder
            ? "Pagina \(pageNumber(of: page)) forse tagliata in alto: prova dal vetro"
            : "Pagina \(pageNumber(of: page)) forse tagliata in alto: sposta un po' il foglio e riprova"
    }
    /// Modifica a mano in corso su una pagina: ritaglio o rotazione di pochi gradi.
    enum PageEdit { case crop, tilt }
    private(set) var pageEdit: PageEdit?
    /// Pagina intera come si vede (già girata), su cui si lavora; `nil` finché non è pronta.
    private(set) var editImage: CGImage?
    var cropDraft = PageCrop.full
    var tiltDraft = 0.0
    private var editPageID: ScannedPage.ID?
    var isEditing: Bool { pageEdit != nil }
    private var statusBeforeEdit = ""
    /// Schermata mostrata nella finestra.
    var screen: AppScreen = .home

    // MARK: Stato

    private(set) var isScanning = false
    private(set) var isSaving = false
    private(set) var progress: Double?
    private(set) var statusMessage = "Ricerca scanner in corso…"
    var errorMessage: String?
    /// Problema nel preparare l'email dopo un «Salva e invia»: l'avviso offre di mostrare i file nel Finder.
    var mailProblem: String?
    /// File dell'ultimo «Salva e invia», da mostrare nel Finder se l'email non parte.
    private(set) var lastSentFiles: [URL] = []
    private let mailComposer = MailComposer()
    /// Lettura del testo delle pagine, avviata appena arrivano: al salvataggio è di solito già pronta.
    private let textReader = PageTextReader()
    private var textTasks: [ScannedPage.ID: Task<[RecognizedLine], Never>] = [:]

    // MARK: Altre schermate

    /// Archivio dei documenti salvati, usato dalla ricerca.
    let library: DocumentLibrary
    /// Stato della schermata Converti.
    let convert: ConvertModel
    /// Stato della schermata «Chiedi al cappello».
    let assistant = AssistantModel()

    // MARK: Diagnostica

    /// File del registro diagnostico attivo; `nil` = modalità diagnostica spenta.
    private(set) var diagnosticFileURL: URL?
    var isDiagnosticsOn: Bool { diagnosticFileURL != nil }

    // MARK: Interni

    let isDemo: Bool
    private let discovery: UnifiedDiscovery
    private let diagnostics: DiagnosticSession
    private let preferences: ScanPreferences
    private let searchTimeout: Duration
    private var discoveryTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private var scanTask: Task<Void, Never>?
    /// L'utente ha scelto uno scanner in questa sessione: la selezione automatica non lo cambia più.
    private var userChoseEntry = false
    /// Si incrementa a ogni cambio di modo colore, per scartare le anteprime calcolate col modo vecchio.
    private var previewGeneration = 0

    init(
        launch: LaunchOptions = .current,
        preferences: ScanPreferences = ScanPreferences(),
        searchTimeout: Duration = .seconds(10)
    ) {
        let diagnostics = DiagnosticSession()
        self.diagnostics = diagnostics
        self.preferences = preferences
        self.searchTimeout = searchTimeout
        self.isDemo = launch.demo
        let library = DocumentLibrary()
        self.library = library
        self.convert = ConvertModel(library: library)
        self.settings = preferences.loadSettings().automatic
        self.advanced = preferences.loadAdvancedOptions()
        self.discovery = UnifiedDiscovery(engines: Self.engines(launch: launch, diagnostics: diagnostics))
        if launch.diagnostics {
            Task { await self.setDiagnostics(true) }
        }
    }

    /// Motori in ordine di priorità. Il mock compare solo con `--demo` o `MASCAMAGIC_DEMO=1`.
    static func engines(launch: LaunchOptions, diagnostics: DiagnosticSession) -> [any ScanEngine] {
        var engines: [any ScanEngine] = []
        engines.append(ESCLScanEngine(diagnostics: diagnostics))
        engines.append(BrotherScanEngine(diagnostics: diagnostics))
        engines.append(ImageCaptureScanEngine(diagnostics: diagnostics))
        if launch.demo {
            engines.append(Self.demoEngine())
        }
        return engines
    }

    /// Mock dimostrativo instradato come Image Capture: con `kind: .brother` finirebbe al motore Brother vero.
    static func demoEngine() -> MockScanEngine {
        let base = MockScanEngine.demo()
        let devices = base.devices.map { device in
            var copy = device
            copy.protocolKind = .imageCapture
            return copy
        }
        return MockScanEngine(
            kind: .imageCapture,
            devices: devices,
            capabilitiesByDevice: base.capabilitiesByDevice,
            feederPageCount: base.feederPageCount,
            stepDelay: base.stepDelay
        )
    }

    // MARK: Proprietà derivate

    var selectedEntry: ScannerEntry? { entries.first { $0.id == selectedEntryID } }
    var isBusy: Bool { isScanning || isSaving }
    var canScan: Bool { selectedEntry != nil && !isBusy && !isEditing }
    var canSave: Bool { !checkedPages.isEmpty && !isBusy && !isEditing }
    /// Pagine spuntate, nell'ordine del documento.
    var checkedPages: [ScannedPage] { pages.filter { checkedPageIDs.contains($0.id) } }
    var allPagesChecked: Bool { !pages.isEmpty && checkedPageIDs.count == pages.count }

    /// Riga di riepilogo per la barra in basso: quante pagine ci sono e quante verranno salvate.
    var pagesSummary: String? {
        guard !pages.isEmpty else { return nil }
        let total = pages.count == 1 ? "1 pagina" : "\(pages.count) pagine"
        let checked = checkedPages.count
        if checked == pages.count { return pages.count == 1 ? total : "\(total), tutte selezionate" }
        return checked == 1 ? "\(total), 1 selezionata" : "\(total), \(checked) selezionate"
    }
    var canClear: Bool { !pages.isEmpty && !isBusy }

    /// Come verranno scritti i file, per il pannello di salvataggio.
    var saveDescription: String? {
        let count = checkedPages.count
        guard count > 1 else { return nil }
        switch settings.outputFormat {
        case .jpeg:
            return "Le \(count) pagine verranno salvate come \(count) file JPG numerati."
        case .pdf:
            return settings.multipagePDF
                ? "Le \(count) pagine verranno salvate in un solo PDF."
                : "Le \(count) pagine verranno salvate come \(count) PDF numerati."
        }
    }

    // MARK: Scoperta

    func start() {
        assistant.onOpenFeature = { [weak self] feature in
            guard let self, !self.isBusy else { return }
            switch feature {
            case .scansione: self.screen = .scan
            case .converti: self.screen = .convert
            case .cerca: self.screen = .search
            }
        }
        guard discoveryTask == nil else { return }
        startDiscovery()
    }

    /// Ricomincia la ricerca dopo lo stato vuoto.
    func searchAgain() {
        Task {
            await discovery.stop()
            discoveryTask = nil
            startDiscovery()
        }
    }

    private func startDiscovery() {
        searchTimedOut = false
        statusMessage = "Ricerca scanner in corso…"
        discoveryTask = Task { [discovery] in
            for await snapshot in await discovery.updates() {
                self.apply(snapshot)
            }
        }
        timeoutTask?.cancel()
        timeoutTask = Task { [searchTimeout] in
            try? await Task.sleep(for: searchTimeout)
            guard !Task.isCancelled, self.entries.isEmpty else { return }
            self.searchTimedOut = true
            self.statusMessage = "Nessuno scanner trovato"
            self.logNote("Nessuno scanner trovato dopo \(searchTimeout.components.seconds) s")
        }
    }

    private func apply(_ snapshot: [ScannerEntry]) {
        entries = snapshot
        if !snapshot.isEmpty { searchTimedOut = false }
        logNote("Scanner trovati: " + (snapshot.isEmpty ? "nessuno" : snapshot.map(Self.describe).joined(separator: "; ")))

        let current = snapshot.contains { $0.id == selectedEntryID } ? selectedEntryID : nil
        var target = current
        if !userChoseEntry {
            // Senza una scelta in questa sessione vale l'ultimo scanner scelto in passato, se c'è.
            if let saved = preferences.lastScannerKey, snapshot.contains(where: { $0.id == saved }) {
                target = saved
            } else if target == nil {
                target = snapshot.first?.id
            }
        } else if target == nil {
            target = snapshot.first?.id
        }
        if target != selectedEntryID { select(target) }

        if !isBusy, !searchTimedOut {
            statusMessage = switch snapshot.count {
            case 0: "Ricerca scanner in corso…"
            case 1: "1 scanner trovato"
            default: "\(snapshot.count) scanner trovati"
            }
        }
    }

    /// Scelta esplicita dell'utente: è l'unico caso in cui lo scanner viene ricordato.
    func chooseEntry(_ id: ScannerEntry.ID) {
        userChoseEntry = true
        preferences.lastScannerKey = id
        select(id)
    }

    private func select(_ id: ScannerEntry.ID?) {
        guard id != selectedEntryID else { return }
        selectedEntryID = id
        capabilities = nil
        guard let entry = selectedEntry else { return }
        Task { await loadCapabilities(for: entry) }
    }

    private func loadCapabilities(for entry: ScannerEntry) async {
        do throws(ScanError) {
            // Prova i collegamenti della voce in ordine e usa il primo che risponde.
            let caps = try await discovery.capabilities(for: entry).capabilities
            guard selectedEntryID == entry.id else { return }
            capabilities = caps
            // La risoluzione dipende dalla sorgente e si decide al momento della scansione.
            settings.source = settings.adapted(to: caps).source
        } catch {
            guard selectedEntryID == entry.id else { return }
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Scansione

    func scan() {
        guard let entry = selectedEntry, canScan else { return }
        isScanning = true
        progress = 0
        errorMessage = nil
        var wanted = outputSettings
        // Il nero puro lo fa l'app dopo le correzioni: allo scanner si chiedono i toni di grigio.
        if wanted.colorMode == .blackAndWhite { wanted.colorMode = .grayscale }
        let requested = capabilities.map { wanted.adapted(to: $0) } ?? wanted
        let corrections = advanced.corrections
        scanTask = Task {
            defer {
                isScanning = false
                progress = nil
                scanTask = nil
            }
            var received = 0
            do {
                logNote("Scansione su \(Self.describe(entry)): \(requested)")
                // La scoperta unificata prova i motori in ordine e ripiega da sola sul successivo.
                for try await event in discovery.scan(entry, settings: requested) {
                    switch event {
                    case let .progress(fraction, message):
                        progress = fraction
                        statusMessage = message
                    case var .page(page):
                        received += 1
                        page.paperSize = requested.paperSize
                        page.corrections = corrections
                        add(page)
                    case let .finished(count):
                        statusMessage = count == 1 ? "1 pagina acquisita" : "\(count) pagine acquisite"
                    }
                }
                logNote("Scansione terminata: \(received) pagine")
            } catch {
                if Self.isCancellation(error) || Task.isCancelled {
                    // Annullare non è un errore: niente avviso, le pagine già arrivate restano.
                    statusMessage = received == 0 ? "Scansione annullata" : "Scansione annullata dopo \(received) pagine"
                    logNote("Scansione annullata dall'utente")
                } else {
                    errorMessage = error.localizedDescription
                    statusMessage = "Scansione non riuscita"
                    logNote("Scansione non riuscita: \(error.localizedDescription)")
                }
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if let scanError = error as? ScanError, scanError == .cancelled { return true }
        return false
    }

    // MARK: Pagine

    private func add(_ page: ScannedPage) {
        pages.append(page)
        checkedPageIDs.insert(page.id)
        selectedPageID = page.id
        renderPreview(of: page)
        readText(of: page)
    }

    private func readText(of page: ScannedPage) {
        textTasks[page.id]?.cancel()
        textTasks[page.id] = Task(priority: .utility) { [textReader] in await textReader.lines(of: page) }
    }

    private func forgetText(of id: ScannedPage.ID) {
        textTasks.removeValue(forKey: id)?.cancel()
    }

    // MARK: Ritaglio e rotazione a mano

    /// Mostra la pagina intera da ritagliare o da girare, ripartendo dalle scelte fatte prima.
    func startEdit(_ edit: PageEdit, on id: ScannedPage.ID) {
        guard !isBusy, !isEditing, var page = pages.first(where: { $0.id == id }) else { return }
        pageEdit = edit
        editPageID = id
        editImage = nil
        cropDraft = (page.crop ?? .full).turned(by: page.quarterTurns)
        tiltDraft = page.manualTilt
        selectedPageID = id
        statusBeforeEdit = statusMessage
        page.crop = nil
        switch edit {
        case .crop:
            statusMessage = "Trascina i quattro angoli, poi premi «Ritaglia qui»"
        case .tilt:
            statusMessage = "Trascina il foglio con il mouse finché le righe sono dritte, poi premi «Va bene»"
            page.manualTilt = 0
        }
        let mode = outputSettings.colorMode
        Task { [page] in
            let rendered = await Self.render(page, mode: mode)
            guard editPageID == id, pageEdit == edit else { return }
            guard let image = rendered?.image else { return cancelEdit() }
            editImage = image
        }
    }

    func cancelEdit() {
        guard isEditing else { return }
        pageEdit = nil
        editPageID = nil
        editImage = nil
        statusMessage = statusBeforeEdit
    }

    func confirmEdit() {
        guard editImage != nil, let edit = pageEdit, let index = pages.firstIndex(where: { $0.id == editPageID }) else {
            return cancelEdit()
        }
        cancelEdit()
        var page = pages[index]
        switch edit {
        case .crop: page.crop = cropDraft.isFull ? nil : cropDraft.turned(by: -page.quarterTurns)
        case .tilt: page.manualTilt = ScannedPage.limitedTilt(tiltDraft)
        }
        guard !page.looksLike(pages[index]) else { return }
        pages[index] = page
        previews[page.id] = nil
        renderPreview(of: page)
        readText(of: page)
    }

    /// Gira una pagina di un quarto in senso orario, nell'anteprima e nel file che si salverà.
    func rotatePage(_ id: ScannedPage.ID) {
        guard !isBusy, let index = pages.firstIndex(where: { $0.id == id }) else { return }
        pages[index].quarterTurns = (pages[index].quarterTurns + 1) % 4
        selectedPageID = id
        renderPreview(of: pages[index])
        readText(of: pages[index])
    }

    /// Numero da mostrare per una pagina: posizione nel documento, partendo da 1.
    func pageNumber(of page: ScannedPage) -> Int {
        (pages.firstIndex { $0.id == page.id } ?? 0) + 1
    }

    func deletePage(_ id: ScannedPage.ID) {
        guard !isBusy, let index = pages.firstIndex(where: { $0.id == id }) else { return }
        pages.remove(at: index)
        forgetText(of: id)
        previews[id] = nil
        checkedPageIDs.remove(id)
        if selectedPageID == id {
            selectedPageID = pages.isEmpty ? nil : pages[min(index, pages.count - 1)].id
        }
        statusMessage = pages.isEmpty ? "Documento vuoto" : (pages.count == 1 ? "1 pagina" : "\(pages.count) pagine")
    }

    func deleteSelectedPage() {
        if let id = selectedPageID { deletePage(id) }
    }

    /// Nuovo documento: toglie tutte le pagine.
    func clearPages() {
        guard !isBusy else { return }
        for page in pages { forgetText(of: page.id) }
        pages = []
        previews = [:]
        checkedPageIDs = []
        selectedPageID = nil
        previewGeneration += 1
    }

    /// Mette o toglie la spunta a una pagina.
    func toggleChecked(_ id: ScannedPage.ID) {
        guard !isBusy else { return }
        if checkedPageIDs.contains(id) { checkedPageIDs.remove(id) } else { checkedPageIDs.insert(id) }
    }

    /// Spunta tutte le pagine, oppure le toglie tutte se lo sono già.
    func toggleAllChecked() {
        guard !isBusy else { return }
        checkedPageIDs = allPagesChecked ? [] : Set(pages.map(\.id))
    }

    /// Dopo un salvataggio riuscito le pagine salvate spariscono: la scansione successiva parte pulita.
    /// Le pagine senza spunta restano dove sono.
    private func removeSaved(_ ids: Set<ScannedPage.ID>) {
        pages.removeAll { ids.contains($0.id) }
        for id in ids {
            previews[id] = nil
            forgetText(of: id)
        }
        checkedPageIDs.subtract(ids)
        if let current = selectedPageID, ids.contains(current) { selectedPageID = pages.last?.id }
    }

    // MARK: Anteprime

    private func renderPreview(of page: ScannedPage) {
        let mode = outputSettings.colorMode
        let generation = previewGeneration
        Task {
            let rendered = await Self.render(page, mode: mode)
            guard generation == previewGeneration,
                  pages.contains(where: { $0.looksLike(page) }) else { return }
            previews[page.id] = rendered?.image
            if rendered?.cutAtTop == true { cutPageIDs.insert(page.id) } else { cutPageIDs.remove(page.id) }
        }
    }

    private func refreshAllPreviews() {
        previewGeneration += 1
        for page in pages { renderPreview(of: page) }
    }

    /// Fuori dal main actor: decodifica, riduzione e conversione del colore.
    nonisolated private static func render(_ page: ScannedPage, mode: ColorMode) async -> PreviewImage? {
        guard let result = try? PreviewRenderer.render(page, mode: mode) else { return nil }
        return PreviewImage(image: result.image, cutAtTop: result.cutAtTop)
    }

    // MARK: Salvataggio

    /// Salva il documento dove sceglie l'utente.
    func save() { save(thenMail: false) }

    /// Salva il documento dove sceglie l'utente, poi apre una nuova email con i file salvati in allegato.
    func saveAndSend() { save(thenMail: true) }

    private func save(thenMail: Bool) {
        guard canSave else { return }
        let panel = NSSavePanel()
        panel.title = thenMail ? "Salva e invia per email" : "Salva scansione"
        panel.prompt = thenMail ? "Salva e invia" : "Salva"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowedContentTypes = [settings.outputFormat == .pdf ? .pdf : .jpeg]
        panel.nameFieldStringValue = "Scansione \(Self.fileDate()).\(settings.outputFormat.fileExtension)"
        if let description = saveDescription { panel.message = description }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let snapshot = checkedPages
        let current = outputSettings
        isSaving = true
        statusMessage = "Salvataggio in corso…"
        Task {
            defer { isSaving = false }
            var text: [ScannedPage.ID: [RecognizedLine]] = [:]
            if current.outputFormat == .pdf {
                for (index, page) in snapshot.enumerated() {
                    if snapshot.count > 1 { statusMessage = "Salvataggio in corso, pagina \(index + 1) di \(snapshot.count)…" }
                    text[page.id] = await textTasks[page.id]?.value
                }
            }
            do throws(ScanError) {
                let written = try await Self.export(snapshot, settings: current, text: text, to: url)
                removeSaved(Set(snapshot.map(\.id)))
                statusMessage = written.count == 1 ? "Salvato \(written[0].lastPathComponent)" : "Salvati \(written.count) file"
                logNote("Salvati: " + written.map(\.path).joined(separator: ", "))
                // Il testo delle pagine viene letto in secondo piano, per ritrovarle con Cerca.
                Task { [library] in await library.register(written, origin: .scan) }
                if thenMail { sendByMail(written) }
            } catch {
                errorMessage = error.localizedDescription
                statusMessage = "Salvataggio non riuscito"
                logNote("Salvataggio non riuscito: \(error.localizedDescription)")
            }
        }
    }

    /// Apre l'email con i file allegati; se non si può, lo dice e offre di mostrarli nel Finder.
    private func sendByMail(_ files: [URL]) {
        lastSentFiles = files
        let subject = files.count == 1
            ? files[0].deletingPathExtension().lastPathComponent
            : "Scansione (\(files.count) file)"
        let opened = mailComposer.compose(attachments: files, subject: subject) { [weak self] message in
            guard let self else { return }
            self.mailProblem = message
            self.statusMessage = "Salvato, ma l'email non è partita"
            self.logNote("Email non preparata: \(message)")
        }
        if opened {
            statusMessage = files.count == 1 ? "Email pronta con il file allegato" : "Email pronta con \(files.count) file allegati"
            logNote("Email aperta con \(files.count) allegati")
        }
    }

    func revealLastSentFiles() {
        guard !lastSentFiles.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(lastSentFiles)
    }

    /// Fuori dal main actor: ripulisce le pagine, le porta nel modo colore scelto e le scrive con `PageExporter`.
    nonisolated private static func export(
        _ pages: [ScannedPage], settings: ScanSettings, text: [ScannedPage.ID: [RecognizedLine]], to url: URL
    ) async throws(ScanError) -> [URL] {
        try PageExporter.write(pages, settings: settings, finished: true, text: text, to: url)
    }

    private static func fileDate() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return formatter.string(from: Date())
    }

    // MARK: Diagnostica

    static var logsFolder: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/MascaMagic", isDirectory: true)
    }

    func setDiagnostics(_ on: Bool) async {
        if on {
            guard diagnosticFileURL == nil else { return }
            let url = Self.logsFolder.appendingPathComponent("diagnostica \(Self.fileDate()).txt")
            let log = await diagnostics.start(fileURL: url)
            diagnosticFileURL = url
            let info = Bundle.main.infoDictionary
            let version = info?["CFBundleShortVersionString"] as? String ?? "?"
            let build = info?["CFBundleVersion"] as? String ?? "?"
            await log.note("MascaMagic \(version) (\(build)), \(ProcessInfo.processInfo.operatingSystemVersionString)")
            await log.note("Scanner già noti: " + (entries.isEmpty ? "nessuno" : entries.map(Self.describe).joined(separator: "; ")))
        } else {
            guard diagnosticFileURL != nil else { return }
            if let log = await diagnostics.current { await log.note("Modalità diagnostica spenta") }
            await diagnostics.stop()
            diagnosticFileURL = nil
        }
    }

    func revealDiagnosticLog() {
        if let url = diagnosticFileURL {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            openLogsFolder()
        }
    }

    func openLogsFolder() {
        let folder = Self.logsFolder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(folder)
    }

    /// Annota un evento dell'app nel registro, se la modalità diagnostica è attiva.
    private func logNote(_ message: String) {
        guard isDiagnosticsOn else { return }
        Task { [diagnostics] in
            if let log = await diagnostics.current { await log.note(message) }
        }
    }

    // MARK: Descrizioni

    static func describe(_ endpoint: ScannerEndpoint) -> String {
        switch endpoint {
        case let .network(host, port, useTLS, _): "\(host):\(port)\(useTLS ? " (TLS)" : "")"
        case .local: "dispositivo locale"
        }
    }

    static func describe(_ entry: ScannerEntry) -> String {
        let device = entry.preferred
        return "\(entry.displayName) [\(device.protocolKind.displayName), \(describe(device.endpoint))]"
    }
}

/// Schermate dell'app: si parte dall'inizio con i tre tasti.
enum AppScreen: Sendable {
    case home, scan, convert, search, assistant
}

/// Opzioni di avvio: `--demo` (o `MASCAMAGIC_DEMO=1`) aggiunge gli scanner finti,
/// `--diagnostica` accende subito la modalità diagnostica.
struct LaunchOptions: Sendable {
    var demo: Bool
    var diagnostics: Bool

    static var current: LaunchOptions {
        let info = ProcessInfo.processInfo
        return LaunchOptions(
            demo: info.arguments.contains("--demo") || info.environment["MASCAMAGIC_DEMO"] == "1",
            diagnostics: info.arguments.contains("--diagnostica")
        )
    }
}

/// `CGImage` è immutabile: si può passare tra contesti di concorrenza.
struct PreviewImage: @unchecked Sendable {
    let image: CGImage
    let cutAtTop: Bool
}
