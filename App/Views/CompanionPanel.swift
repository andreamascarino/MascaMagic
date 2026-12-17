import AppKit
import MascaMagicCore
import SwiftUI

/// Finestrella che resta sopra le altre app con il passo in corso.
///
/// Compare quando MascaMagic passa in secondo piano mentre c'è una spiegazione a passi
/// (per esempio dopo «Aprilo per me», che porta davanti un'altra app) e sparisce quando
/// si torna a MascaMagic. Così l'indicazione resta in vista mentre la si esegue.
/// Mentre c'è la finestrella la finestra grande dell'app si nasconde (scelta di Andrea:
/// «non si duplica, la finestra si trasforma in banner») e ricompare tornando all'app.
@MainActor
final class CompanionPanel {
    private weak var model: AssistantModel?
    private var panel: NSPanel?
    private var observers: [NSObjectProtocol] = []
    /// Dopo «Torna a MascaMagic» la finestrella non ricompare da sola: torna solo con una
    /// nuova domanda o quando si fa aprire qualcosa a MascaMagic.
    private var dismissed = false
    /// La finestra grande, messa da parte mentre c'è la finestrella.
    private weak var hiddenWindow: NSWindow?
    /// Vero mentre la finestra grande è nascosta al posto della finestrella: in quel momento
    /// l'app non deve chiudersi per «ultima finestra chiusa».
    private(set) static var isHoldingMainWindow = false

    init(model: AssistantModel) {
        self.model = model
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.appWentBehind() }
        })
        observers.append(center.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hide()
                self?.restoreMainWindow()
            }
        })
    }

    private func appWentBehind() {
        guard !dismissed, let model, model.hasKey,
              !model.steps.isEmpty || model.isBusy || model.voiceSession else { return }
        show(model)
    }

    private func show(_ model: AssistantModel) {
        let panel = self.panel ?? makePanel(model)
        self.panel = panel
        if let screen = NSScreen.main {
            let area = screen.visibleFrame
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: area.maxX - size.width - 24, y: area.maxY - size.height - 24))
        }
        panel.orderFrontRegardless()
        hideMainWindow()
    }

    private var mainWindow: NSWindow? {
        NSApp.windows.first { !($0 is NSPanel) && $0.canBecomeMain }
    }

    /// Nasconde la finestra grande senza chiuderla: l'app resta aperta e lo stato non si perde.
    /// Non lo fa se sopra c'è un foglio o un pannello (salvataggio, avviso).
    private func hideMainWindow() {
        guard let window = mainWindow, window.isVisible, window.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        hiddenWindow = window
        Self.isHoldingMainWindow = true
        window.orderOut(nil)
    }

    /// `behind`: la finestra torna al suo posto senza passare davanti all'app che si sta usando.
    private func restoreMainWindow(behind: Bool = false) {
        guard let window = hiddenWindow ?? mainWindow else { return }
        hiddenWindow = nil
        if !window.isVisible {
            if behind { window.orderBack(nil) } else { window.makeKeyAndOrderFront(nil) }
        }
        Self.isHoldingMainWindow = false
    }

    /// Chiude la finestrella a fine sessione («ok grazie», tasto di chiusura, apertura di una
    /// schermata dell'app). Con `bringAppFront` MascaMagic torna davanti.
    func close(bringAppFront: Bool) {
        dismissed = true
        hide()
        if bringAppFront {
            NSRunningApplication.current.activate(options: [.activateAllWindows])
            NSApp.activate(ignoringOtherApps: true)
            restoreMainWindow()
            mainWindow?.makeKeyAndOrderFront(nil)
        } else {
            restoreMainWindow(behind: true)
        }
    }

    func hide() {
        panel?.orderOut(nil)
    }

    /// Vero se la finestrella, in vista, copre quel punto dello schermo (coordinate con lo zero in alto a sinistra).
    func covers(_ point: CGPoint) -> Bool {
        guard let panel, panel.isVisible, let primary = NSScreen.screens.first else { return false }
        let frame = panel.frame
        let fromTop = CGRect(x: frame.minX, y: primary.frame.height - frame.maxY, width: frame.width, height: frame.height)
        return fromTop.insetBy(dx: -6, dy: -6).contains(point)
    }

    /// Rimette in vista la finestrella dopo averla tolta di mezzo per un clic.
    func reshow() {
        guard !dismissed else { return }
        panel?.orderFrontRegardless()
    }

    /// Una nuova domanda o un «Aprilo per me»: la finestrella può tornare a comparire.
    func rearm() {
        dismissed = false
    }

    private func makePanel(_ model: AssistantModel) -> NSPanel {
        let size = NSSize(width: 520, height: 360)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .aqua)
        let content = CompanionContent(assistant: model) { [weak self, weak model] in
            // Finisce l'ascolto, si chiude la finestrella e MascaMagic torna davanti.
            model?.closeVoiceSession()
            self?.close(bringAppFront: true)
        }
        let hosting = FirstClickHostingView(rootView: content)
        hosting.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hosting
        return panel
    }
}

/// Il primo clic vale subito, anche se la finestrella non è quella attiva.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct CompanionContent: View {
    @Bindable var assistant: AssistantModel
    let goBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                HatView(mood: assistant.mood, isThinking: assistant.isBusy)
                    .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 6) {
                    if assistant.isActing {
                        Text("Lo faccio subito…")
                            .font(.system(size: 22, weight: .bold))
                    } else if assistant.isBusy {
                        Text("Ci sto pensando…")
                            .font(.system(size: 22, weight: .bold))
                    } else if let step = assistant.currentStep {
                        Text("PASSO \(assistant.stepIndex + 1) DI \(assistant.steps.count)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.coral)
                        Text(step.text)
                            .font(.system(size: 21, weight: .bold))
                            .minimumScaleFactor(0.7)
                        if let detail = step.detail, !detail.isEmpty {
                            Text(detail)
                                .font(.system(size: 16))
                                .foregroundStyle(Theme.inkSoft)
                                .minimumScaleFactor(0.8)
                        }
                    } else {
                        Text(assistant.say)
                            .font(.system(size: 21, weight: .bold))
                            .minimumScaleFactor(0.7)
                    }
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .overlay(alignment: .bottomLeading) {
                    // Durante l'ascolto: lo dice, e mostra le parole man mano che le capisce.
                    if assistant.isListening {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Image(systemName: "waveform")
                            Text(assistant.question.isEmpty ? "Ti ascolto…" : assistant.question)
                                .lineLimit(2)
                        }
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.coral)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            // Due righe: così ogni tasto ha lo spazio per la scritta intera.
            VStack(spacing: 10) {
                if let step = assistant.currentStep, let action = step.action {
                    Button { assistant.perform(action) } label: {
                        Text(step.actionLabel ?? "Aprilo per me").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BigButtonStyle(kind: .primary, height: 48, fontSize: 17))
                    .disabled(assistant.isBusy)
                }
                HStack(spacing: 10) {
                    if let step = assistant.currentStep {
                        let isLast = assistant.stepIndex + 1 >= assistant.steps.count
                        Button { assistant.nextStep() } label: {
                            Text(isLast ? "Finito!" : "Fatto, e adesso?").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(BigButtonStyle(kind: step.action == nil ? .primary : .secondary, height: 48, fontSize: 17))
                        .disabled(assistant.isBusy)
                    }
                    // Sempre premibile: è il modo di chiudere anche mentre ascolta o lavora.
                    Button(action: goBack) {
                        Text(assistant.voiceSession ? "Chiudi e torna a MascaMagic" : "Torna a MascaMagic")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(BigButtonStyle(height: 48, fontSize: 17))
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 26)
        .padding(.bottom, 16)
        .frame(width: 520, height: 360)
        .background(Theme.ground)
        .preferredColorScheme(.light)
    }
}
