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

    /// Porta davanti l'app la cui finestra sta subito dietro MascaMagic: è quella su cui la
    /// persona stava lavorando. L'ordine delle finestre si legge senza permessi. Falso se non c'è.
    static func bringAppBehindToFront() async -> Bool {
        let own = ProcessInfo.processInfo.processIdentifier
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {
            guard info[kCGWindowLayer as String] as? Int == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32, pid != own,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  (bounds["Width"] as? Double ?? 0) > 100, (bounds["Height"] as? Double ?? 0) > 60,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular else { continue }
            NSApp.yieldActivation(to: app)
            _ = app.activate(options: [])
            await waitForOtherApp(seconds: 2)
            // Un attimo perché la finestra diventi quella in uso.
            try? await Task.sleep(for: .milliseconds(200))
            return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        }
        return false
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
        case .chiudifinestra: if !pressWindowButton("AXCloseButton") { tap(keyCode: 13, flags: .maskCommand) }
        case .chiudischeda: tap(keyCode: 13, flags: .maskCommand)
        case .riducifinestra: if !pressWindowButton("AXMinimizeButton") { tap(keyCode: 46, flags: .maskCommand) }
        case .esciapp: tap(keyCode: 12, flags: .maskCommand)
        }
    }

    /// Preme il tasto rosso (o giallo) della finestra davanti con l'Accessibilità, senza vedere lo
    /// schermo. Se ci sono modifiche da salvare è l'app a chiederlo, come con un clic vero.
    private static func pressWindowButton(_ name: String) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, otherAppIsFront else { return false }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)
        guard let window = element(app, "AXFocusedWindow") ?? element(app, "AXMainWindow"),
              let button = element(window, name) else { return false }
        // Un esito incerto (l'app chiede se salvare) non si ritenta: si chiuderebbe un'altra finestra.
        AXUIElementPerformAction(button, "AXPress" as CFString)
        return true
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

    // MARK: Mouse

    static func click(at point: CGPoint, double: Bool) {
        let source = CGEventSource(stateID: .combinedSessionState)
        func clickOnce(_ count: Int64) {
            for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
                guard let event = CGEvent(
                    mouseEventSource: source, mouseType: kind, mouseCursorPosition: point, mouseButton: .left
                ) else { continue }
                event.setIntegerValueField(.mouseEventClickState, value: count)
                event.post(tap: .cghidEventTap)
            }
        }
        CGEvent(mouseEventSource: source, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
            .post(tap: .cghidEventTap)
        clickOnce(1)
        if double { clickOnce(2) }
    }

    /// Punto dello schermo principale dato in millesimi della schermata (0…1000).
    static func screenPoint(xPerMille: Double, yPerMille: Double) -> CGPoint {
        let bounds = CGDisplayBounds(CGMainDisplayID())
        return CGPoint(
            x: bounds.minX + bounds.width * xPerMille / 1000,
            y: bounds.minY + bounds.height * yPerMille / 1000
        )
    }

    /// Cerca nell'app davanti (finestra in uso, poi barra dei menu) l'elemento con quella
    /// scritta e ne dà il centro. Se ce n'è più d'uno sceglie il più vicino a `near`.
    static func locate(named name: String, near: CGPoint?) -> CGPoint? {
        let wanted = plain(name)
        guard !wanted.isEmpty, let front = NSWorkspace.shared.frontmostApplication, otherAppIsFront else { return nil }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 1.0)

        var found: [(score: Int, box: CGRect)] = []
        var visited = 0
        func visit(_ node: AXUIElement, depth: Int) {
            guard depth <= 18, visited < 4000 else { return }
            visited += 1
            var best = 0
            for attributeName in ["AXTitle", "AXDescription", "AXValue"] {
                guard let text = attribute(node, attributeName) as? String else { continue }
                let candidate = plain(text)
                if candidate.isEmpty { continue }
                if candidate == wanted {
                    best = max(best, 3)
                } else if candidate.hasPrefix(wanted) {
                    best = max(best, 2)
                } else if wanted.count >= 3, candidate.contains(wanted), candidate.count <= wanted.count * 4 {
                    best = max(best, 1)
                }
            }
            if best > 0, let box = rect(of: node), box.width > 2, box.height > 2 {
                let role = attribute(node, "AXRole") as? String ?? ""
                let pressable = ["AXButton", "AXMenuItem", "AXMenuBarItem", "AXLink", "AXCheckBox", "AXRadioButton",
                                 "AXPopUpButton", "AXMenuButton", "AXTab", "AXCell", "AXRow"].contains(role)
                found.append((best * 2 + (pressable ? 1 : 0), box))
            }
            guard let children = attribute(node, "AXChildren") as? [AXUIElement] else { return }
            for child in children { visit(child, depth: depth + 1) }
        }
        if let window = element(app, "AXFocusedWindow") ?? element(app, "AXMainWindow") { visit(window, depth: 0) }
        if found.isEmpty, let menuBar = element(app, "AXMenuBar") { visit(menuBar, depth: 0) }

        guard let top = found.map({ $0.score }).max() else { return nil }
        let boxes = found.filter { $0.score == top }.map { $0.box }
        let centers = boxes.map { CGPoint(x: $0.midX, y: $0.midY) }
        guard let near else { return centers.first }
        return centers.min { hypot($0.x - near.x, $0.y - near.y) < hypot($1.x - near.x, $1.y - near.y) }
    }

    /// Testo ridotto all'osso per i confronti: minuscolo, senza accenti, puntini e spazi ai bordi.
    private static func plain(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "...", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
