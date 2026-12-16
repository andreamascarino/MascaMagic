import SwiftUI

/// Schermata Converti: due scelte in alto, poi una zona grande dove trascinare o scegliere il documento.
struct ConvertView: View {
    @Bindable var model: AppModel
    @State private var isTargeted = false

    private var convert: ConvertModel { model.convert }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 18) {
                BackButton { model.screen = .home }
                    .disabled(convert.isWorking)
                Text("Converti").font(.system(size: 32, weight: .bold))
            }
            HStack(spacing: 16) {
                ChoiceButton(title: "Fai diventare PDF", isOn: convert.mode == .toPDF) { convert.mode = .toPDF }
                ChoiceButton(title: "Da PDF a testo per Word", isOn: convert.mode == .toWord) { convert.mode = .toWord }
            }
            .disabled(convert.isWorking)
            dropZone
            Text(hint)
                .font(.system(size: 17))
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 28)
        .frame(maxWidth: 1180, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .alert(
            "Conversione non riuscita",
            isPresented: Binding(get: { convert.errorMessage != nil }, set: { if !$0 { convert.errorMessage = nil } }),
            actions: { Button("OK") { convert.errorMessage = nil } },
            message: { Text(convert.errorMessage ?? "") }
        )
        .alert(
            "Email non pronta",
            isPresented: Binding(get: { convert.mailProblem != nil }, set: { if !$0 { convert.mailProblem = nil } }),
            actions: {
                Button("Mostra il file nel Finder") {
                    convert.mailProblem = nil
                    convert.revealSaved()
                }
                Button("OK", role: .cancel) { convert.mailProblem = nil }
            },
            message: { Text(convert.mailProblem ?? "") }
        )
    }

    private var hint: String {
        switch convert.mode {
        case .toPDF:
            "Vanno bene foto, PDF, documenti di Word, Pages, OpenOffice e WordCraft, tabelle, presentazioni e pagine web salvate. "
                + "Più file insieme diventano un solo PDF. L'originale resta com'è."
        case .toWord:
            "Si recupera il testo da modificare, anche da un PDF scansionato. L'impaginazione, le tabelle e le immagini non si conservano."
        }
    }

    private var dropZone: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return VStack(spacing: 16) {
            switch convert.phase {
            case .idle:
                zoneIcon(convert.mode == .toPDF ? "doc.badge.arrow.up" : "doc.text")
                Text(convert.mode == .toPDF ? "Trascina qui il documento" : "Trascina qui il PDF")
                    .font(.system(size: 30, weight: .bold))
                Text("oppure").font(.system(size: 18)).foregroundStyle(Theme.inkSoft)
                Button(convert.mode == .toPDF ? "Scegli un documento…" : "Scegli un PDF…") { convert.choose() }
                    .buttonStyle(BigButtonStyle(kind: .primary, height: 68, fontSize: 23))
            case let .working(message):
                ProgressView().controlSize(.large)
                Text(message).font(.system(size: 24, weight: .semibold))
            case let .ready(url):
                zoneIcon("checkmark")
                Text("Pronto: \(url.lastPathComponent)")
                    .font(.system(size: 26, weight: .bold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                HStack(spacing: 16) {
                    Button { convert.save(thenMail: false) } label: {
                        BigLabel("Salva", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(BigButtonStyle(kind: .primary, height: 60, fontSize: 20))
                    Button { convert.save(thenMail: true) } label: {
                        BigLabel("Salva e invia", systemImage: "envelope")
                    }
                    .buttonStyle(BigButtonStyle(height: 60, fontSize: 20))
                }
                Button("Scegli un altro documento") { convert.reset() }
                    .buttonStyle(BigButtonStyle(height: 48, fontSize: 17))
            case let .saved(url):
                zoneIcon("checkmark")
                Text("Documento salvato").font(.system(size: 30, weight: .bold))
                Text("\(url.lastPathComponent)\nnella cartella \(url.deletingLastPathComponent().lastPathComponent)")
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                HStack(spacing: 16) {
                    Button("Converti un altro documento") { convert.reset() }
                        .buttonStyle(BigButtonStyle(kind: .primary, height: 60, fontSize: 20))
                    Button { convert.revealSaved() } label: {
                        BigLabel("Fammi vedere dov'è", systemImage: "folder")
                    }
                    .buttonStyle(BigButtonStyle(height: 60, fontSize: 20))
                }
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(shape.fill(isTargeted ? Theme.coralTint : Color.white))
        .overlay(
            shape.strokeBorder(
                isTargeted ? Theme.coral : Theme.inkSoft.opacity(0.6),
                style: StrokeStyle(lineWidth: 3, dash: [10, 7])
            )
        )
        .dropDestination(for: URL.self) { urls, _ in
            guard !convert.isWorking, !urls.isEmpty else { return false }
            convert.convert(urls)
            return true
        } isTargeted: { isTargeted = $0 }
    }

    private func zoneIcon(_ systemImage: String) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 36, weight: .regular))
            .foregroundStyle(Theme.coral)
            .frame(width: 80, height: 80)
            .background(Theme.coralTint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Tasto di scelta a due stati: quello attivo ha bordo corallo e spunta.
struct ChoiceButton: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title).font(.system(size: 21, weight: .semibold)).foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Theme.coral, in: Circle())
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(shape.fill(isOn ? Theme.coralTint : Color.white))
            .overlay(shape.strokeBorder(isOn ? Theme.coral : Theme.lineStrong, lineWidth: isOn ? 3 : 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
