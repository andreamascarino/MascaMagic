import Foundation

/// Un documento salvato dall'app, con il testo che contiene: serve alla ricerca.
public struct DocumentRecord: Codable, Sendable, Hashable, Identifiable {
    public enum Origin: String, Codable, Sendable {
        case scan
        case conversion
    }

    public var id: UUID
    /// Percorso del file sul disco.
    public var path: String
    /// Nome mostrato: il nome del file senza estensione.
    public var title: String
    public var date: Date
    public var pageCount: Int
    public var origin: Origin
    /// Testo riconosciuto nel documento (può essere vuoto).
    public var text: String

    public init(
        id: UUID = UUID(),
        path: String,
        title: String,
        date: Date,
        pageCount: Int,
        origin: Origin,
        text: String
    ) {
        self.id = id
        self.path = path
        self.title = title
        self.date = date
        self.pageCount = pageCount
        self.origin = origin
        self.text = String(text.prefix(Self.maxTextLength))
    }

    /// Oltre questa lunghezza il testo viene tagliato: tiene piccolo l'archivio.
    public static let maxTextLength = 20_000
}

/// Ricerca semplice: ogni parola scritta deve comparire nel nome o nel testo,
/// senza badare a maiuscole, accenti e alla vocale finale (bolletta trova bollette).
public enum DocumentSearch {
    /// Minuscole, senza accenti.
    public static func normalize(_ string: String) -> String {
        let decomposed = string.lowercased().decomposedStringWithCanonicalMapping
        var result = String.UnicodeScalarView()
        for scalar in decomposed.unicodeScalars where scalar.properties.generalCategory != .nonspacingMark {
            result.append(scalar)
        }
        return String(result)
    }

    /// Parole della richiesta, normalizzate e ridotte alla radice.
    public static func tokens(of query: String) -> [String] {
        normalize(query)
            .split { !($0.isLetter || $0.isNumber) }
            .map { stem(String($0)) }
            .filter { !$0.isEmpty }
    }

    /// Toglie la vocale finale alle parole lunghe, così singolare e plurale coincidono.
    static func stem(_ word: String) -> String {
        guard word.count > 4, let last = word.last, "aeiou".contains(last) else { return word }
        return String(word.dropLast())
    }

    /// Documenti che contengono tutte le parole, i più pertinenti e recenti per primi.
    /// Con la richiesta vuota restituisce tutto, dal più recente.
    public static func search(_ records: [DocumentRecord], query: String, since: Date? = nil) -> [DocumentRecord] {
        let wanted = tokens(of: query)
        var scored: [(record: DocumentRecord, score: Int)] = []
        for record in records {
            if let since, record.date < since { continue }
            let title = normalize(record.title)
            let text = normalize(record.text)
            var score = 0
            var matchesAll = true
            for token in wanted {
                if title.contains(token) {
                    score += 3
                } else if text.contains(token) {
                    score += 1
                } else {
                    matchesAll = false
                    break
                }
            }
            if matchesAll { scored.append((record, score)) }
        }
        return scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.record.date > $1.record.date }
            .map(\.record)
    }
}

/// Archivio dei documenti salvati, tenuto in un file JSON.
public actor DocumentIndex {
    private let fileURL: URL
    private var records: [DocumentRecord]?

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// Tutti i documenti noti. Un archivio mancante o illeggibile vale come vuoto.
    public func all() -> [DocumentRecord] {
        if let records { return records }
        var loaded: [DocumentRecord] = []
        if let data = try? Data(contentsOf: fileURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            loaded = (try? decoder.decode([DocumentRecord].self, from: data)) ?? []
        }
        records = loaded
        return loaded
    }

    /// Aggiunge un documento; se il percorso c'era già, lo sostituisce.
    public func add(_ record: DocumentRecord) throws(ScanError) {
        var current = all()
        current.removeAll { $0.path == record.path }
        current.append(record)
        try store(current)
    }

    /// Toglie dall'archivio i documenti con questi percorsi (file spostati o cancellati).
    public func remove(paths: Set<String>) throws(ScanError) {
        guard !paths.isEmpty else { return }
        let current = all().filter { !paths.contains($0.path) }
        try store(current)
    }

    private func store(_ updated: [DocumentRecord]) throws(ScanError) {
        records = updated
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(updated).write(to: fileURL, options: .atomic)
        } catch {
            throw ScanError.io("archivio dei documenti: \(error.localizedDescription)")
        }
    }
}
