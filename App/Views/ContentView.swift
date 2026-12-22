import MascaMagicCore
import SwiftUI

/// Finestra principale: mostra la schermata scelta dall'inizio.
struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        GeometryReader { proxy in
          Group {
            switch model.screen {
            case .home: HomeView(model: model)
            case .scan: ScanView(model: model)
            case .convert: ConvertView(model: model)
            case .search: SearchView(model: model)
            case .assistant: AssistantView(model: model)
            }
        }
          .frame(width: proxy.size.width, height: proxy.size.height)
          .environment(\.uiScale, Theme.scale(for: proxy.size))
        }
        .background(Theme.ground)
        .foregroundStyle(Theme.ink)
        .tint(Theme.coral)
        .alert(
            "Errore",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }),
            actions: { Button("OK") { model.errorMessage = nil } },
            message: { Text(model.errorMessage ?? "") }
        )
        .alert(
            "Email non pronta",
            isPresented: Binding(get: { model.mailProblem != nil }, set: { if !$0 { model.mailProblem = nil } }),
            actions: {
                Button("Mostra il file nel Finder") {
                    model.mailProblem = nil
                    model.revealLastSentFiles()
                }
                Button("OK", role: .cancel) { model.mailProblem = nil }
            },
            message: { Text(model.mailProblem ?? "") }
        )
    }
}

/// Schermata di scansione: anteprima a sinistra, opzioni a destra, tasti in basso.
struct ScanView: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                PreviewPane(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(Theme.lineStrong).frame(width: 1)
                SettingsPane(model: model)
                    .frame(width: 384 * u)
                    .disabled(model.isEditing)
            }
            Rectangle().fill(Theme.lineStrong).frame(height: 1)
            BottomBar(model: model)
        }
    }
}

/// Barra in basso. Sopra, una riga per lo stato e l'avanzamento, di solito quasi vuota;
/// sotto, i tasti, che restano fermi e della stessa larghezza qualunque cosa succeda.
struct BottomBar: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10 * u) {
            statusRow
                .frame(height: 24 * u)
            HStack(spacing: 14 * u) {
                BackButton { model.screen = .home }
                    .disabled(model.isBusy || model.isEditing)
                Spacer(minLength: 8 * u)
                if model.isScanning {
                    // «Annulla» prende il posto di «Scansiona»: gli altri tasti non si muovono.
                    Button { model.cancelScan() } label: { BigLabel("Annulla", systemImage: "xmark") }
                        .buttonStyle(BigButtonStyle(minWidth: 170))
                } else {
                    Button { model.scan() } label: { BigLabel("Scansiona", systemImage: "scanner") }
                        .buttonStyle(BigButtonStyle(kind: model.pages.isEmpty ? .primary : .secondary, minWidth: 170))
                        .disabled(!model.canScan)
                }
                Button { model.save() } label: { BigLabel("Salva", systemImage: "square.and.arrow.down") }
                    .buttonStyle(BigButtonStyle(kind: model.pages.isEmpty ? .secondary : .primary, minWidth: 130))
                    .disabled(!model.canSave)
                    .help("Salva le pagine selezionate in una cartella a scelta.")
                Button { model.saveAndSend() } label: { BigLabel("Salva e invia", systemImage: "envelope") }
                    .buttonStyle(BigButtonStyle(minWidth: 190))
                    .disabled(!model.canSave)
                    .help("Salva le pagine selezionate e apre una nuova email con il file già allegato.")
            }
        }
        .padding(.horizontal, 28 * u)
        .padding(.top, 12 * u)
        .padding(.bottom, 16 * u)
        .background(Color.white)
    }

    /// Stato, avanzamento e avvisi: tutto ciò che cambia mentre si lavora sta qui, non tra i tasti.
    private var statusRow: some View {
        HStack(spacing: 12 * u) {
            if model.isBusy {
                if let progress = model.progress, model.isScanning {
                    ProgressView(value: progress).frame(width: 180 * u)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            Text(model.statusMessage)
                .lineLimit(1)
                .truncationMode(.middle)
            if let warning = model.cutPageWarning, !model.isBusy {
                Text("·").accessibilityHidden(true)
                Label(warning, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
            } else if let summary = model.pagesSummary, !model.isBusy {
                Text("·").accessibilityHidden(true)
                Text(summary).lineLimit(1)
            }
            if model.isDiagnosticsOn {
                Button {
                    model.revealDiagnosticLog()
                } label: {
                    Label("Diagnostica attiva", systemImage: "record.circle")
                        .foregroundStyle(Theme.coral)
                }
                .buttonStyle(.plain)
                .help("La modalità diagnostica registra lo scambio con lo scanner. Clic per vedere il file.")
            }
            if model.isDemo {
                Text("Modalità dimostrativa")
                    .font(.caption)
                    .padding(.horizontal, 6 * u)
                    .padding(.vertical, 2 * u)
                    .background(.yellow.opacity(0.3), in: Capsule())
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 16 * u))
        .foregroundStyle(Theme.inkSoft)
    }
}
