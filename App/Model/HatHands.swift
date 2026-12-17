import AppKit
import ApplicationServices
import MascaMagicCore

/// Le «mani» di MascaMagic: scrive testo e preme tasti nell'app che sta davanti.
///
/// Serve il permesso «Accessibilità». Si usano solo eventi di tastiera, e un clic per
/// mettere il cursore nella zona di testo principale della finestra davanti.
@MainActor
enum HatHands {
    static func hasAccess() -> Bool {
        AXIsProcessTrusted()
    }

    /// Chiede il permesso e apre il pannello giusto. Come per lo schermo, con la firma ad hoc
    /// il permesso della versione di prima non vale: prima si cancella la voce vecchia.
    static func requestAccess() {
        if let bundleID = Bundle.main.bundleIdentifier {
            let reset = Process()
            reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            reset.arguments = ["reset", "Accessibility", bundleID]
            reset.standardOutput = FileHandle.nullDevice
            reset.standardError = FileHandle.nullDevice
            if (try? reset.run()) != nil { reset.waitUntilExit() }
        }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Vero se davanti c'è un'altra app (e non MascaMagic stesso).
    static var otherAppIsFront: Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        return front.processIdentifier != ProcessInfo.processInfo.processIdentifier
    }

    /// Aspetta che un'altra app venga davanti, al massimo `seconds`.
    static func waitForOtherApp(seconds: Double) async {
        let giri = Int(seconds / 0.1)
        for _ in 0..<max(giri, 1) {
            if otherAppIsFront { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    // MARK: Tastiera

    /// Batte il testo dove si trova il cursore, a piccoli pezzi; gli a capo diventano il tasto Invio.
    static func type(_ text: String) async {
        let righe = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        for (indice, riga) in righe.enumerated() {
            if indice > 0 {
                tap(keyCode: 36, flags: [])
                try? await Task.sleep(for: .milliseconds(40))
            }
            var pezzo: [UniChar] = []
            for carattere in riga {
                pezzo.append(contentsOf: Array(String(carattere).utf16))
                if pezzo.count >= 16 {
                    post(unicode: pezzo)
                    pezzo.removeAll(keepingCapacity: true)
                    try? await Task.sleep(for: .milliseconds(14))
                }
            }
            if !pezzo.isEmpty {
                post(unicode: pezzo)
                try? await Task.sleep(for: .milliseconds(14))
            }
        }
    }

    static func press(_ key: AssistantKey) {
        switch key {
        case .invio: tap(keyCode: 36, flags: [])
        case .tab: tap(keyCode: 48, flags: [])
        case .cancella: tap(keyCode: 51, flags: [])
        case .esc: tap(keyCode: 53, flags: [])
        case .spazio: tap(keyCode: 49, flags: [])
        case .su: tap(keyCode: 126, flags: [])
        case .giu: tap(keyCode: 125, flags: [])
        case .sinistra: tap(keyCode: 123, flags: [])
        case .destra: tap(keyCode: 124, flags: [])
        case .nuovo: tap(keyCode: 45, flags: .maskCommand)
        case .salva: tap(keyCode: 1, flags: .maskCommand)
        case .copia: tap(keyCode: 8, flags: .maskCommand)
        case .incolla: tap(keyCode: 9, flags: .maskCommand)
        case .taglia: tap(keyCode: 7, flags: .maskCommand)
        case .annulla: tap(keyCode: 6, flags: .maskCommand)
        case .selezionatutto: tap(keyCode: 0, flags: .maskCommand)
        }
    }

    private static func tap(keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { continue }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
    }

    private static func post(unicode: [UniChar]) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown) else { continue }
            event.flags = []
            event.keyboardSetUnicodeString(stringLength: unicode.count, unicodeString: unicode)
            event.post(tap: .cghidEventTap)
        }
    }

    // MARK: Zona di testo principale

    /// Mette il cursore nella zona di testo più grande della finestra davanti (per esempio il
    /// corpo di un messaggio di posta) con un clic al suo centro. Falso se non la trova.
    @discardableResult
    static func focusMainTextArea() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, otherAppIsFront else { return false }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let window = element(app, "AXFocusedWindow") ?? element(app, "AXMainWindow") else { return false }

        var best: CGRect?
        var visited = 0
        func visit(_ node: AXUIElement, depth: Int) {
            guard depth <= 14, visited < 2500 else { return }
            visited += 1
            let role = attribute(node, "AXRole") as? String
            if role == "AXTextArea" || role == "AXWebArea", let box = rect(of: node),
               box.width > 60, box.height > 30 {
                if best.map({ box.width * box.height > $0.width * $0.height }) ?? true { best = box }
            }
            guard let children = attribute(node, "AXChildren") as? [AXUIElement] else { return }
            for child in children { visit(child, depth: depth + 1) }
        }
        visit(window, depth: 0)

        guard let area = best else { return false }
        let point = CGPoint(x: area.midX, y: area.midY)
        let before = CGEvent(source: nil)?.location
        let source = CGEventSource(stateID: .combinedSessionState)
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: source, mouseType: kind, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
        if let before {
            CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: before, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
        return true
    }

    private static func attribute(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func element(_ node: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(node, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func rect(of node: AXUIElement) -> CGRect? {
        guard let position = attribute(node, "AXPosition"), let size = attribute(node, "AXSize"),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: point, size: extent)
    }

    // MARK: Posta

    /// Indirizzo `mailto:` che apre un nuovo messaggio nel programma di posta predefinito.
    static func mailURL(to: String, subject: String, body: String) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = to
        var items: [URLQueryItem] = []
        if !subject.isEmpty { items.append(URLQueryItem(name: "subject", value: subject)) }
        if !body.isEmpty { items.append(URLQueryItem(name: "body", value: body)) }
        if !items.isEmpty { parts.queryItems = items }
        return parts.url
    }
}
