import AppKit
import MascaMagicCore
import SwiftUI

/// Schermata Cerca: un campo grande, qualche scelta rapida e l'elenco dei documenti trovati.
struct SearchView: View {
    @Bindable var model: AppModel
    @State private var query = ""
    @State private var thisMonthOnly = false
    @State private var results: [DocumentRecord] = []
    @State private var hasSearched = false
    @FocusState private var isFieldFocused: Bool

    private static let quickSearches = ["Bollette", "Ricevute", "Banca"]

    private struct SearchKey: Equatable {
        var query: String
        var thisMonthOnly: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 18) {
                BackButton { model.screen = .home }
                Text("Che documento cerchi?").font(.system(size: 32, weight: .bold))
            }
            HStack(spacing: 14) {
                HStack(spacing: 14) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityHidden(true)
                    TextField("Scrivi di cosa parla, per esempio: bolletta della luce", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 26))
                        .focused($isFieldFocused)
                        .accessibilityLabel("Che documento cerchi?")
                    if !query.isEmpty {
                        Button {
                            query = ""
                            isFieldFocused = true
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 26))
                                .foregroundStyle(Theme.inkSoft)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Cancella quello che hai scritto")
                        .accessibilityLabel("Cancella quello che hai scritto")
                    }
                }
                .padding(.horizontal, 20)
                .frame(height: 72)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.coral, lineWidth: 3))
            }
            HStack(spacing: 10) {
                Text("Oppure scegli:")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.inkSoft)
                ForEach(Self.quickSearches, id: \.self) { word in
                    Chip(title: word, isOn: query.caseInsensitiveCompare(word) == .orderedSame) {
                        query = query.caseInsensitiveCompare(word) == .orderedSame ? "" : word
                    }
                }
                Chip(title: "Questo mese", isOn: thisMonthOnly) { thisMonthOnly.toggle() }
            }
            resultList
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 28)
        .frame(maxWidth: 1180, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .onAppear { isFieldFocused = true }
        .task(id: SearchKey(query: query, thisMonthOnly: thisMonthOnly)) {
            let since = thisMonthOnly ? Calendar.current.dateInterval(of: .month, for: Date())?.start : nil
            let found = await model.library.search(query, since: since)
            guard !Task.isCancelled else { return }
            results = found
            hasSearched = true
        }
    }

    @ViewBuilder private var resultList: some View {
        if results.isEmpty {
            VStack(spacing: 10) {
                if hasSearched {
                    Text(emptyTitle).font(.system(size: 24, weight: .bold))
                    Text(emptyText)
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(results) { record in
                        ResultRow(record: record)
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }

    private var isFiltering: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty || thisMonthOnly
    }

    private var emptyTitle: String {
        isFiltering ? "Non ho trovato niente" : "Ancora nessun documento"
    }

    private var emptyText: String {
        isFiltering
            ? "Prova con un'altra parola, o con meno parole."
            : "Qui compaiono i documenti che salvi con MascaMagic,\ndopo una scansione o una conversione."
    }
}

/// Scelta rapida sotto il campo di ricerca.
private struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isOn ? Color.white : Theme.ink)
                .padding(.horizontal, 20)
                .frame(height: 48)
                .background(Capsule().fill(isOn ? Theme.coral : Color.white))
                .overlay(Capsule().strokeBorder(isOn ? Theme.coral : Theme.lineStrong, lineWidth: 2))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Riga di un documento trovato: nome, quando e come è nato, tasto Apri.
private struct ResultRow: View {
    let record: DocumentRecord

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "d MMMM yyyy"
        return formatter
    }()

    private var url: URL { URL(fileURLWithPath: record.path) }

    private var subtitle: String {
        let verb = record.origin == .scan ? "Scansionato" : "Convertito"
        let pages = record.pageCount == 1 ? "1 pagina" : "\(record.pageCount) pagine"
        return "\(verb) il \(Self.dateFormatter.string(from: record.date)) · \(pages)"
    }

    var body: some View {
        HStack(spacing: 18) {
            Text(url.pathExtension.uppercased())
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.coral)
                .frame(width: 46, height: 58)
                .background(Theme.coralTint, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(record.title)
                    .font(.system(size: 21, weight: .bold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer(minLength: 8)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } label: {
                Image(systemName: "folder")
            }
            .buttonStyle(BigButtonStyle(height: 54, fontSize: 20))
            .help("Mostra il file nel Finder")
            .accessibilityLabel("Mostra \(record.title) nel Finder")
            Button("Apri") { NSWorkspace.shared.open(url) }
                .buttonStyle(BigButtonStyle(height: 54, fontSize: 20))
                .accessibilityLabel("Apri \(record.title)")
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(height: 84)
        .card()
    }
}
