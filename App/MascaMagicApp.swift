import AppKit
import SwiftUI

@main
struct MascaMagicApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        // Una sola finestra: la scoperta e lo stato della scansione sono unici.
        Window("MascaMagic", id: "principale") {
            ContentView(model: model)
                .frame(minWidth: 1000, minHeight: 700)
                .preferredColorScheme(.light)
                .background(WindowKeeper())
                .task { model.start() }
        }
        .defaultSize(width: 1440, height: 960)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nuovo documento") { model.clearPages() }
                    .keyboardShortcut("n")
                    .disabled(!model.canClear)
            }
            CommandGroup(replacing: .saveItem) {
                Button("Salva…") { model.save() }
                    .keyboardShortcut("s")
                    .disabled(!model.canSave)
                Button("Salva e invia per email…") { model.saveAndSend() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!model.canSave)
            }
            CommandMenu("Scansione") {
                Button("Scansiona") { model.scan() }
                    .keyboardShortcut("r")
                    .disabled(!model.canScan)
                Button("Annulla scansione") { model.cancelScan() }
                    .keyboardShortcut(".")
                    .disabled(!model.isScanning)
                Divider()
                Button("Elimina pagina selezionata") { model.deleteSelectedPage() }
                    .keyboardShortcut(.delete)
                    .disabled(model.selectedPageID == nil || model.isBusy)
                Divider()
                Button("Cerca di nuovo gli scanner") { model.searchAgain() }
            }
            CommandMenu("Assistente") {
                Button(model.assistant.isPreparingCopy ? "Sto preparando la copia…" : "Prepara una copia per un altro Mac…") {
                    model.assistant.preparePersonalCopy()
                }
                .disabled(model.assistant.isPreparingCopy)
                Button("Scegli una voce migliore…") { model.assistant.openVoiceSettings() }
            }
            CommandMenu("Diagnostica") {
                Toggle("Modalità diagnostica", isOn: Binding(
                    get: { model.isDiagnosticsOn },
                    set: { on in Task { await model.setDiagnostics(on) } }
                ))
                .keyboardShortcut("d", modifiers: [.command, .option])
                Button("Mostra il registro nel Finder") { model.revealDiagnosticLog() }
                    .disabled(!model.isDiagnosticsOn)
                Button("Apri la cartella dei registri") { model.openLogsFolder() }
            }
        }
    }
}

/// Chiusa la finestra, l'app termina: senza finestra non c'è altro da fare.
/// Fa eccezione il momento in cui la finestra è solo nascosta perché al suo posto c'è la
/// finestrella dell'assistente: per macOS anche quella è «l'ultima finestra chiusa», e senza
/// questo controllo l'app si chiudeva invece di diventare il banner (prova di Andrea, 17/12/2026).
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !CompanionPanel.isHoldingMainWindow
    }
}
