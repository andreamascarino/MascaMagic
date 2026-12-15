import MascaScanCore
import SwiftUI

/// Finestra principale: mostra la schermata scelta dall'inizio.
struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            switch model.screen {
            case .home: HomeView(model: model)
            case .scan: ScanView(model: model)
            case .convert: ConvertView(model: model)
            case .search: SearchView(model: model)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                PreviewPane(model: model)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Rectangle().fill(Theme.lineStrong).frame(width: 1)
                SettingsPane(model: model)
                    .frame(width: 384)
            }
            Rectangle().fill(Theme.lineStrong).frame(height: 1)
            BottomBar(model: model)
        }
    }
}

/// Barra in basso: Inizio, stato, indicatore diagnostico, Scansiona, Annulla, Salva e Salva e invia.
struct BottomBar: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 16) {
            BackButton { model.screen = .home }
                .disabled(model.isBusy)
            if model.isBusy {
                if let progress = model.progress, model.isScanning {
                    ProgressView(value: progress).frame(width: 120)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(model.statusMessage)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let summary = model.pagesSummary, !model.isBusy {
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
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.yellow.opacity(0.3), in: Capsule())
                }
            }
            .font(.system(size: 16))
            .foregroundStyle(Theme.inkSoft)
            .padding(.leading, 4)
            Spacer(minLength: 8)
            if model.isScanning {
                Button("Annulla") { model.cancelScan() }
                    .buttonStyle(BigButtonStyle())
            }
            Button { model.scan() } label: { BigLabel("Scansiona", systemImage: "scanner") }
                .buttonStyle(BigButtonStyle(kind: model.pages.isEmpty ? .primary : .secondary))
                .disabled(!model.canScan)
            Button { model.save() } label: { BigLabel("Salva", systemImage: "square.and.arrow.down") }
                .buttonStyle(BigButtonStyle(kind: model.pages.isEmpty ? .secondary : .primary))
                .disabled(!model.canSave)
                .help("Salva le pagine selezionate in una cartella a scelta.")
            Button { model.saveAndSend() } label: { BigLabel("Salva e invia", systemImage: "envelope") }
                .buttonStyle(BigButtonStyle())
                .disabled(!model.canSave)
                .help("Salva le pagine selezionate e apre una nuova email con il file già allegato.")
        }
        .padding(.horizontal, 28)
        .frame(height: 100)
        .background(Color.white)
    }
}
