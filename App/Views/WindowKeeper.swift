import AppKit
import SwiftUI

/// Apre la finestra principale bella grande la prima volta, poi ricorda misura e posizione.
/// Le salva l'app stessa, senza contare sulla memoria di macOS; la chiave è nuova, così la misura
/// più grande vale una volta anche per chi aveva già usato l'app.
struct WindowKeeper: NSViewRepresentable {
    func makeNSView(context: Context) -> KeeperView { KeeperView() }
    func updateNSView(_ view: KeeperView, context: Context) {}

    final class KeeperView: NSView {
        private static let key = "finestraPrincipale2"
        private static let wanted = NSSize(width: 1440, height: 960)
        private weak var kept: NSWindow?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window, window !== kept else { return }
            kept = window
            // Dopo che SwiftUI ha finito di sistemare la finestra, altrimenti rimette la sua misura.
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window else { return }
                self.place(window)
                let center = NotificationCenter.default
                for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification] {
                    center.addObserver(self, selector: #selector(self.save), name: name, object: window)
                }
            }
        }

        private func place(_ window: NSWindow) {
            if let saved = UserDefaults.standard.string(forKey: Self.key) {
                let frame = NSRectFromString(saved)
                // Uno schermo staccato nel frattempo: la barra del titolo deve restare raggiungibile.
                let title = NSRect(x: frame.minX, y: frame.maxY - 40, width: frame.width, height: 40)
                let isReachable = NSScreen.screens.contains { $0.visibleFrame.intersection(title).width >= 200 }
                if frame.width >= 600, frame.height >= 400, isReachable {
                    window.setFrame(frame, display: true)
                    return
                }
            }
            guard let area = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
            // Chi l'aveva già allargata di suo la ritrova com'era.
            guard window.frame.width < Self.wanted.width || window.frame.height < Self.wanted.height else { return save() }
            let width = min(Self.wanted.width, area.width * 0.94), height = min(Self.wanted.height, area.height * 0.94)
            window.setFrame(
                NSRect(x: area.midX - width / 2, y: area.midY - height / 2, width: width, height: height), display: true
            )
            save()
        }

        @objc private func save() {
            guard let window = kept, !window.styleMask.contains(.fullScreen), !window.isMiniaturized else { return }
            UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.key)
        }
    }
}
