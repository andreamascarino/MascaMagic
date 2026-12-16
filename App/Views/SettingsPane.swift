import MascaMagicCore
import SwiftUI

/// Opzioni a destra: scanner trovati, parametri di scansione, formato del file.
/// Ogni riga è un bersaglio grande: si preme la riga intera.
struct SettingsPane: View {
    @Bindable var model: AppModel

    private var caps: ScannerCapabilities? { model.capabilities }
    /// Riga di opzione aperta in questo momento (una sola alla volta).
    @State private var openRow: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("Scanner") {
                    scannerList
                }
                if let entry = model.selectedEntry {
                    protocolFooter(for: entry)
                        .padding(.top, -12)
                }

                section("Scansione") {
                    OptionRow(
                        title: "Sorgente",
                        openRow: $openRow,
                        options: (caps?.sources ?? ScanSource.allCases).map { ($0, $0.displayName) },
                        selection: $model.settings.source
                    )
                    rowDivider
                    OptionRow(
                        title: "Colore",
                        openRow: $openRow,
                        options: (caps?.colorModes ?? ColorMode.allCases).map { ($0, $0.displayName) },
                        selection: $model.settings.colorMode
                    )
                    rowDivider
                    OptionRow(
                        title: "Risoluzione",
                        openRow: $openRow,
                        options: resolutions.map { ($0, "\($0) DPI") },
                        selection: $model.settings.resolution
                    )
                    rowDivider
                    OptionRow(
                        title: "Formato carta",
                        openRow: $openRow,
                        options: paperSizes.map { ($0, $0.displayName) },
                        selection: $model.settings.paperSize
                    )
                }
                .disabled(model.selectedEntry == nil)

                section("File") {
                    HStack {
                        Text("Formato")
                        Spacer()
                        FormatSwitch(selection: $model.settings.outputFormat)
                    }
                    .rowFrame()
                    rowDivider
                    HStack(spacing: 14) {
                        Text("Qualità \(Int((model.settings.jpegQuality * 100).rounded()))%")
                        Slider(value: $model.settings.jpegQuality, in: 0.3...1)
                            .controlSize(.large)
                    }
                    .rowFrame()
                    if model.settings.outputFormat == .pdf {
                        rowDivider
                        Toggle("Un solo PDF con tutte le pagine", isOn: $model.settings.multipagePDF)
                            .toggleStyle(.switch)
                            .rowFrame()
                    }
                }
                if let description = model.saveDescription {
                    Text(description)
                        .font(.system(size: 15))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, -12)
                }
            }
            .font(.system(size: 18))
            .padding(.horizontal, 26)
            .padding(.vertical, 22)
        }
        .disabled(model.isBusy)
    }

    private var rowDivider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 19, weight: .bold))
            VStack(spacing: 0) { content() }
                .card()
        }
    }

    @ViewBuilder private var scannerList: some View {
        if model.entries.isEmpty {
            if model.searchTimedOut {
                HStack {
                    Text("Nessuno scanner trovato").foregroundStyle(Theme.inkSoft)
                    Spacer()
                    Button("Cerca di nuovo") { model.searchAgain() }
                        .buttonStyle(BigButtonStyle(height: 40, fontSize: 15))
                }
                .rowFrame()
            } else {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Ricerca in corso…").foregroundStyle(Theme.inkSoft)
                    Spacer()
                }
                .rowFrame()
            }
        } else {
            ForEach(Array(model.entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 { rowDivider }
                ScannerRow(
                    entry: entry,
                    isSelected: entry.id == model.selectedEntryID,
                    showsChoice: model.entries.count > 1
                ) {
                    model.chooseEntry(entry.id)
                }
            }
        }
    }

    private func protocolFooter(for entry: ScannerEntry) -> some View {
        let device = entry.preferred
        var text = "Protocollo: \(device.protocolKind.displayName) · \(AppModel.describe(device.endpoint))"
        let others = entry.availableProtocols.dropFirst().map(\.displayName)
        if !others.isEmpty { text += "\nRaggiungibile anche con: " + others.joined(separator: ", ") }
        return Text(text).font(.system(size: 12)).foregroundStyle(Theme.inkSoft).textSelection(.enabled)
    }

    /// Risoluzioni offerte; include sempre quella corrente, così la riga non resta senza valore.
    private var resolutions: [Int] {
        var values = caps?.resolutions ?? [100, 150, 200, 300, 600]
        if !values.contains(model.settings.resolution) { values.append(model.settings.resolution) }
        return values.sorted()
    }

    /// Formati carta offerti: sul piano quelli dichiarati dallo scanner, se li conosce.
    private var paperSizes: [PaperSize] {
        var values = PaperSize.allCases
        if model.settings.source == .flatbed, let limited = caps?.flatbedPaperSizes, !limited.isEmpty {
            values = limited
        }
        if !values.contains(model.settings.paperSize) { values.append(model.settings.paperSize) }
        return values
    }
}

private extension View {
    /// Misure comuni delle righe di opzione: alte 52 punti, con margine laterale.
    func rowFrame() -> some View {
        self
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
    }
}

/// Riga di opzione: premendola si aprono sotto le scelte, con la stessa grafica del resto.
/// Niente menu di sistema: le scelte sono righe grandi, quella attiva ha la spunta corallo.
private struct OptionRow<Value: Hashable>: View {
    let title: String
    @Binding var openRow: String?
    let options: [(value: Value, name: String)]
    @Binding var selection: Value

    init(title: String, openRow: Binding<String?>, options: [(Value, String)], selection: Binding<Value>) {
        self.title = title
        self._openRow = openRow
        self.options = options.map { (value: $0.0, name: $0.1) }
        self._selection = selection
    }

    private var isOpen: Bool { openRow == title }

    private var currentName: String {
        options.first { $0.value == selection }?.name ?? ""
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { openRow = isOpen ? nil : title }
            } label: {
                HStack(spacing: 10) {
                    Text(title)
                    Spacer()
                    Text(currentName).fontWeight(.semibold)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.coral)
                        .accessibilityHidden(true)
                }
                .rowFrame()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title): \(currentName)")
            .accessibilityHint(isOpen ? "Chiude le scelte" : "Mostra le scelte")

            if isOpen {
                ForEach(options, id: \.value) { option in
                    let isCurrent = option.value == selection
                    Button {
                        selection = option.value
                        withAnimation(.easeInOut(duration: 0.15)) { openRow = nil }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20))
                                .foregroundStyle(isCurrent ? Theme.coral : Theme.inkSoft)
                                .accessibilityHidden(true)
                            Text(option.name).fontWeight(isCurrent ? .semibold : .regular)
                            Spacer()
                        }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .background(isCurrent ? Theme.coralTint : Theme.ground)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isCurrent ? .isSelected : [])
                }
            }
        }
    }
}

/// Scelta tra JPG e PDF con due tasti grandi affiancati.
private struct FormatSwitch: View {
    @Binding var selection: OutputFormat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        HStack(spacing: 0) {
            ForEach(OutputFormat.allCases, id: \.self) { format in
                Button {
                    selection = format
                } label: {
                    Text(format.displayName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(format == selection ? Color.white : Theme.ink)
                        .frame(width: 84, height: 38)
                        .background(format == selection ? Theme.coral : Color.white)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(format == selection ? .isSelected : [])
            }
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.lineStrong, lineWidth: 2))
    }
}

/// Riga dell'elenco scanner: nome e, se ce n'è più di uno, il segno di quello scelto.
private struct ScannerRow: View {
    let entry: ScannerEntry
    let isSelected: Bool
    let showsChoice: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if showsChoice {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isSelected ? Theme.coral : Theme.inkSoft)
                } else {
                    Circle().fill(Theme.ok).frame(width: 14, height: 14)
                }
                Text(entry.displayName)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
            }
            .rowFrame()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
