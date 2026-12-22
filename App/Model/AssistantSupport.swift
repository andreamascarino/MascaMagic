import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import MascaMagicCore
import Security
@preconcurrency import ScreenCaptureKit

// MARK: - Trasporto HTTP verso l'API

/// Invia la richiesta all'API di Anthropic con `URLSession` e restituisce stato e corpo.
struct URLSessionAssistantTransport: AssistantTransport {
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    func send(body: Data, headers: [String: String]) async throws -> AssistantHTTPResponse {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.timeoutInterval = 300
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 300
        configuration.timeoutIntervalForResource = 600
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AssistantError.network("Risposta non valida dal server.")
            }
            return AssistantHTTPResponse(status: http.statusCode, body: data)
        } catch let error as AssistantError {
            throw error
        } catch {
            throw AssistantError.network(error.localizedDescription)
        }
    }
}

// MARK: - Portachiavi

/// La chiave dell'API sta solo nel Portachiavi: mai in file, registri o UserDefaults.
enum AssistantKeychain {
    private static let service = "it.mascamagic.MascaMagic.assistente"
    private static let account = "chiave-api"

    private static var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data,
              let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8) else { return false }
        SecItemDelete(baseQuery as CFDictionary)
        var item = baseQuery
        item[kSecValueData as String] = data
        item[kSecAttrLabel as String] = "MascaMagic, chiave del cappello"
        if let access = openAccess() {
            item[kSecAttrAccess as String] = access
            if SecItemAdd(item as CFDictionary, nil) == errSecSuccess { return true }
            // Se il Portachiavi rifiuta l'accesso aperto si ripiega su quello normale.
            item[kSecAttrAccess as String] = nil
            SecItemDelete(baseQuery as CFDictionary)
        }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    /// Accesso che non lega la voce alla firma dell'app.
    ///
    /// Con la firma ad hoc ogni nuova versione ha una firma diversa: una voce normale del
    /// Portachiavi farebbe comparire, a ogni aggiornamento, la finestra di macOS che chiede
    /// la password del Mac, e a un rifiuto l'app richiederebbe la chiave. Qui la lettura è
    /// permessa senza richiesta; la chiave resta comunque cifrata nel Portachiavi dell'utente.
    /// Le funzioni sono segnate come superate da Apple ma sono l'unica strada senza un
    /// certificato di firma stabile.
    private static func openAccess() -> SecAccess? {
        var access: SecAccess?
        guard SecAccessCreate("MascaMagic, chiave del cappello" as CFString, nil, &access) == errSecSuccess,
              let access else { return nil }
        guard let list = SecAccessCopyMatchingACLList(access, kSecACLAuthorizationDecrypt) as? [SecACL],
              !list.isEmpty else { return nil }
        for acl in list {
            // Elenco delle applicazioni nullo = qualsiasi applicazione, senza richiesta.
            guard SecACLSetContents(acl, nil, "MascaMagic, chiave del cappello" as CFString, []) == errSecSuccess
            else { return nil }
        }
        return access
    }

    static func delete() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

// MARK: - Fatti sul Mac

/// Raccoglie informazioni tecniche sul Mac (nessun dato personale) da dare al cappello.
enum MacFactsCollector {
    @MainActor
    static func collect() -> MacFacts {
        var facts: [MacFact] = []

        let version = ProcessInfo.processInfo.operatingSystemVersion
        var system = "macOS \(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        switch version.majorVersion {
        case 14: system += " (Sonoma)"
        case 15: system += " (Sequoia)"
        case 26: system += " (Tahoe)"
        default: break
        }
        facts.append(MacFact(label: "Sistema", value: system))

        if let model = hardwareModel() {
            facts.append(MacFact(label: "Modello", value: model))
        }
        #if arch(arm64)
        facts.append(MacFact(label: "Processore", value: "Apple Silicon"))
        #else
        facts.append(MacFact(label: "Processore", value: "Intel"))
        #endif

        if let language = Locale.preferredLanguages.first {
            facts.append(MacFact(label: "Lingua", value: language))
        }

        let apps = installedAppNames()
        if !apps.isEmpty {
            facts.append(MacFact(label: "App installate", value: apps.joined(separator: ", ")))
        }

        let printers = NSPrinter.printerNames
        facts.append(MacFact(label: "Stampanti", value: printers.isEmpty ? "nessuna" : printers.joined(separator: ", ")))

        if let free = freeSpaceGB() {
            facts.append(MacFact(label: "Spazio libero", value: "\(free) GB"))
        }

        if let probe = URL(string: "https://www.apple.com"),
           let browser = NSWorkspace.shared.urlForApplication(toOpen: probe) {
            facts.append(MacFact(label: "Browser predefinito", value: appName(browser)))
        }

        if let front = NSWorkspace.shared.frontmostApplication?.localizedName {
            facts.append(MacFact(label: "App in primo piano", value: front))
        }
        return MacFacts(facts: facts)
    }

    private static func hardwareModel() -> String? {
        var size = 0
        guard sysctlbyname("hw.model", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("hw.model", &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }

    private static func appName(_ url: URL) -> String {
        url.deletingPathExtension().lastPathComponent
    }

    private static func installedAppNames() -> [String] {
        var names = Set<String>()
        for folder in ["/Applications", "/System/Applications"] {
            let url = URL(fileURLWithPath: folder, isDirectory: true)
            let contents = (try? FileManager.default.contentsOfDirectory(
                at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            )) ?? []
            for item in contents where item.pathExtension.lowercased() == "app" {
                names.insert(appName(item))
            }
        }
        return Array(names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.prefix(150))
    }

    private static func freeSpaceGB() -> Int? {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let bytes = values.volumeAvailableCapacityForImportantUsage else { return nil }
        return Int(bytes / 1_000_000_000)
    }
}

// MARK: - Cattura dello schermo

/// Permesso e cattura della schermata (escluse le finestre di questa app).
enum ScreenGrabber {
    static func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Chiede il permesso e apre il pannello giusto delle Impostazioni.
    ///
    /// Con la firma ad hoc ogni nuova versione dell'app è, per macOS, un'app diversa: il permesso
    /// dato alla versione di prima resta in elenco acceso ma non vale più. Per questo prima si
    /// cancella la voce vecchia (`tccutil reset`, solo per questa app e solo per lo schermo),
    /// così macOS lo richiede da capo e l'interruttore che si accende è quello buono.
    @MainActor
    static func requestPermission() {
        if let bundleID = Bundle.main.bundleIdentifier {
            let reset = Process()
            reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            reset.arguments = ["reset", "ScreenCapture", bundleID]
            reset.standardOutput = FileHandle.nullDevice
            reset.standardError = FileHandle.nullDevice
            if (try? reset.run()) != nil { reset.waitUntilExit() }
        }
        _ = CGRequestScreenCaptureAccess()
        openSettings()
    }

    @MainActor
    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Schermata dello schermo principale in JPEG (lato lungo al massimo 1568 px); `nil` se non riesce.
    static func captureJPEG() async -> Data? {
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let mainID = CGMainDisplayID()
            guard let display = content.displays.first(where: { $0.displayID == mainID }) ?? content.displays.first else {
                return nil
            }
            let ownID = Bundle.main.bundleIdentifier
            let ownApps = content.applications.filter { $0.bundleIdentifier == ownID }
            let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])

            let configuration = SCStreamConfiguration()
            let longSide = CGFloat(max(display.width, display.height))
            let factor = min(1, 1568 / max(longSide, 1))
            configuration.width = max(1, Int((CGFloat(display.width) * factor).rounded()))
            configuration.height = max(1, Int((CGFloat(display.height) * factor).rounded()))
            configuration.showsCursor = true

            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
            return jpegData(from: image)
        } catch {
            return nil
        }
    }

    private static func jpegData(from image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.7]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

// MARK: - Voce

/// Riceve gli eventi del sintetizzatore. Classe NSObject separata: i metodi sono
/// `nonisolated` e rimandano tutto al MainActor attraverso la callback.
private final class HatVoiceDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    let fineParlato: @Sendable (ObjectIdentifier) -> Void

    init(fineParlato: @escaping @Sendable (ObjectIdentifier) -> Void) {
        self.fineParlato = fineParlato
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        fineParlato(ObjectIdentifier(utterance))
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        fineParlato(ObjectIdentifier(utterance))
    }
}

/// Voce di MascaMagic: quella propria inclusa nell'app (`BundledVoice`) se c'è,
/// altrimenti la migliore voce italiana del Mac.
@MainActor
final class HatVoice {
    private let bundled = BundledVoice()
    private let synthesizer = AVSpeechSynthesizer()
    private var delegate: HatVoiceDelegate?
    /// Frasi ancora in corso o in cancellazione (tenute vive finché non arriva la loro fine).
    private var inCorso: [ObjectIdentifier: AVSpeechUtterance] = [:]
    private var correnteID: ObjectIdentifier?
    /// Chiamata quando la frase corrente finisce di essere letta (non quando viene interrotta da noi).
    var onFinish: (@MainActor () -> Void)?

    init() {
        let d = HatVoiceDelegate { [weak self] id in
            Task { @MainActor in self?.terminata(id) }
        }
        delegate = d
        synthesizer.delegate = d
        bundled.onFinish = { [weak self] in self?.onFinish?() }
        bundled.onFailure = { [weak self] rest in self?.speakWithSystemVoice(rest) }
    }

    /// Restituisce vero se la lettura è partita.
    @discardableResult
    func speak(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        correnteID = nil
        synthesizer.stopSpeaking(at: .immediate)
        if BundledVoice.isAvailable, bundled.speak(trimmed) { return true }
        return speakWithSystemVoice(trimmed)
    }

    @discardableResult
    private func speakWithSystemVoice(_ trimmed: String) -> Bool {
        guard !trimmed.isEmpty else { return false }
        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = Self.bestItalianVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.94
        let id = ObjectIdentifier(utterance)
        inCorso[id] = utterance
        correnteID = id
        synthesizer.speak(utterance)
        return true
    }

    /// La voce italiana migliore tra quelle installate: premium, poi ottimizzata, poi normale.
    /// Le voci «da gioco» (Eloquence e simili) si scartano: sono quelle che suonano metalliche.
    static func bestItalianVoice() -> AVSpeechSynthesisVoice? {
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            guard voice.language.hasPrefix("it") else { return false }
            let id = voice.identifier.lowercased()
            return !id.contains("eloquence") && !id.contains("speech.synthesis.voice")
        }
        func score(_ voice: AVSpeechSynthesisVoice) -> Int {
            voice.quality.rawValue * 10 + (voice.language == "it-IT" ? 1 : 0)
        }
        return candidates.max { score($0) < score($1) } ?? AVSpeechSynthesisVoice(language: "it-IT")
    }

    /// Vero se è installata almeno una voce italiana ottimizzata o premium.
    static var hasGoodItalianVoice: Bool {
        (bestItalianVoice()?.quality.rawValue ?? 0) >= AVSpeechSynthesisVoiceQuality.enhanced.rawValue
    }

    /// Prepara la voce mentre si aspetta la risposta.
    func warmUp() { BundledVoice.warmUp() }

    func stop() {
        bundled.stop()
        correnteID = nil
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func terminata(_ id: ObjectIdentifier) {
        inCorso[id] = nil
        guard correnteID == id else { return }
        correnteID = nil
        onFinish?()
    }
}
