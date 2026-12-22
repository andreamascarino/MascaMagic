import MascaMagicCore
import SwiftUI

/// Opzioni a destra: scanner trovati, da dove arrivano i fogli, colore, formato del file.
/// Il resto (risoluzione, A4, qualità, pulizia, testo cercabile) è automatico: vedi `ScanSettings.automatic`.
struct SettingsPane: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel

    private var caps: ScannerCapabilities? { model.capabilities }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22 * u) {
                section("Scanner") {
                    scannerList
                }
                if let entry = model.selectedEntry {
                    protocolFooter(for: entry)
                        .padding(.top, -12 * u)
                }

                VStack(alignment: .leading, spacing: 10 * u) {
                    Text("Dove sono i fogli").font(.system(size: 19 * u, weight: .bold))
                    HStack(spacing: 12 * u) {
                        ChoiceTile("Vetro", systemImage: "doc", isOn: model.settings.source == .flatbed) {
                            model.settings.source = .flatbed
                        }
                        .disabled(!isAvailable(.flatbed))
                        ChoiceTile("Fogli multipli", systemImage: "doc.on.doc", isOn: model.settings.source == .feeder) {
                            model.settings.source = .feeder
                        }
                        .disabled(!isAvailable(.feeder))
                    }
                    // Altezza fissa: cambiando scelta, i tasti sotto non si spostano.
                    Text(sourceHint)
                        .font(.system(size: 16 * u))
                        .foregroundStyle(Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 42 * u, alignment: .topLeading)
                }

                VStack(alignment: .leading, spacing: 10 * u) {
                    Text("Colore").font(.system(size: 19 * u, weight: .bold))
                    HStack(spacing: 12 * u) {
                        ChoiceTile("Colore", systemImage: "paintpalette", isOn: model.settings.colorMode == .color) {
                            model.settings.colorMode = .color
                        }
                        ChoiceTile("Bianco e nero", systemImage: "circle.lefthalf.filled", isOn: model.settings.colorMode != .color) {
                            model.settings.colorMode = .grayscale
                        }
                    }
                }

                section("File") {
                    HStack {
                        Text("Formato")
                        Spacer()
                        FormatSwitch(selection: $model.settings.outputFormat)
                    }
                    .rowFrame()
                }
                if let description = model.saveDescription {
                    Text(description)
                        .font(.system(size: 15 * u))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, -12 * u)
                }
            }
            .font(.system(size: 18 * u))
            .padding(.horizontal, 26 * u)
            .padding(.vertical, 22 * u)
        }
        .disabled(model.isBusy)
    }

    private var rowDivider: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10 * u) {
            Text(title).font(.system(size: 19 * u, weight: .bold))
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
                HStack(spacing: 10 * u) {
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
        return Text(text).font(.system(size: 12 * u)).foregroundStyle(Theme.inkSoft).textSelection(.enabled)
    }

    /// Finché lo scanner non ha detto che cosa sa fare, entrambe le scelte restano libere.
    private func isAvailable(_ source: ScanSource) -> Bool { caps?.sources.contains(source) ?? true }

    private var sourceHint: String {
        if !isAvailable(.feeder) { return "Questo scanner ha solo il vetro: un foglio alla volta." }
        return model.settings.source == .flatbed
            ? "Un foglio alla volta, appoggiato sul vetro."
            : "Metti i fogli nel vassoio in alto: li prende tutti, uno dopo l'altro."
    }
}

private extension View {
    /// Misure comuni delle righe di opzione: alte 52 punti, con margine laterale.
    func rowFrame() -> some View { modifier(RowFrame()) }
}

private struct RowFrame: ViewModifier {
    @Environment(\.uiScale) private var u

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 20 * u)
            .frame(maxWidth: .infinity, minHeight: 52 * u, alignment: .leading)
    }
}

/// Tasto grande con icona per scegliere tra due possibilità affiancate; quella attiva è bordata di corallo.
private struct ChoiceTile: View {
    @Environment(\.uiScale) private var u
    let title: String
    let systemImage: String
    let isOn: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, systemImage: String, isOn: Bool, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isOn = isOn
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18 * u, style: .continuous)
        Button(action: action) {
            VStack(spacing: 8 * u) {
                Image(systemName: systemImage)
                    .font(.system(size: 26 * u, weight: .semibold))
                    .foregroundStyle(isOn ? Theme.coral : Theme.inkSoft)
                    .frame(height: 32 * u)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 18 * u, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 92 * u)
            .background(shape.fill(isOn ? Theme.coralTint : Color.white))
            .overlay(shape.strokeBorder(isOn ? Theme.coral : Theme.lineStrong, lineWidth: isOn ? 3 : 2))
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Scelta tra JPG e PDF con due tasti grandi affiancati.
private struct FormatSwitch: View {
    @Environment(\.uiScale) private var u
    @Binding var selection: OutputFormat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12 * u, style: .continuous)
        HStack(spacing: 0) {
            ForEach(OutputFormat.allCases, id: \.self) { format in
                Button {
                    selection = format
                } label: {
                    Text(format.displayName)
                        .font(.system(size: 17 * u, weight: .semibold))
                        .foregroundStyle(format == selection ? Color.white : Theme.ink)
                        .frame(width: 84 * u, height: 38 * u)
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
    @Environment(\.uiScale) private var u
    let entry: ScannerEntry
    let isSelected: Bool
    let showsChoice: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12 * u) {
                if showsChoice {
                    Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                        .font(.system(size: 20 * u))
                        .foregroundStyle(isSelected ? Theme.coral : Theme.inkSoft)
                } else {
                    Circle().fill(Theme.ok).frame(width: 14 * u, height: 14 * u)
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
