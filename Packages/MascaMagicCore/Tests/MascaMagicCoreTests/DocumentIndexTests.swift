import Foundation
import Testing
@testable import MascaMagicCore

@Suite("Archivio e ricerca dei documenti")
struct DocumentIndexTests {
    private func record(_ title: String, text: String = "", daysAgo: Double = 0) -> DocumentRecord {
        DocumentRecord(
            path: "/tmp/\(title).pdf",
            title: title,
            date: Date(timeIntervalSince1970: 1_800_000_000 - daysAgo * 86_400),
            pageCount: 1,
            origin: .scan,
            text: text
        )
    }

    @Test("La ricerca ignora maiuscole e accenti")
    func ricercaSenzaAccenti() {
        let records = [record("Qualità dell'aria"), record("Ricevuta")]
        #expect(DocumentSearch.search(records, query: "QUALITA").map(\.title) == ["Qualità dell'aria"])
    }

    @Test("Singolare e plurale trovano lo stesso documento")
    func singolarePlurale() {
        let records = [record("Bolletta luce novembre"), record("Contratto")]
        #expect(DocumentSearch.search(records, query: "bollette").map(\.title) == ["Bolletta luce novembre"])
    }

    @Test("Tutte le parole devono comparire, nel nome o nel testo")
    func tutteLeParole() {
        let records = [
            record("Scansione 1", text: "Fornitura di energia elettrica, bolletta di marzo"),
            record("Bolletta gas"),
        ]
        #expect(DocumentSearch.search(records, query: "bolletta energia").map(\.title) == ["Scansione 1"])
        #expect(DocumentSearch.search(records, query: "bolletta").count == 2)
    }

    @Test("Il nome pesa più del testo, poi vale la data più recente")
    func ordinamento() {
        let records = [
            record("Scansione vecchia", text: "banca", daysAgo: 1),
            record("Banca estratto", daysAgo: 30),
            record("Scansione nuova", text: "banca", daysAgo: 0),
        ]
        #expect(DocumentSearch.search(records, query: "banca").map(\.title)
            == ["Banca estratto", "Scansione nuova", "Scansione vecchia"])
    }

    @Test("Richiesta vuota: tutto dal più recente, con il filtro sulla data")
    func richiestaVuota() {
        let records = [record("A", daysAgo: 40), record("B", daysAgo: 2)]
        #expect(DocumentSearch.search(records, query: "  ").map(\.title) == ["B", "A"])
        let since = Date(timeIntervalSince1970: 1_800_000_000 - 10 * 86_400)
        #expect(DocumentSearch.search(records, query: "", since: since).map(\.title) == ["B"])
    }

    @Test("L'archivio salva, rilegge, sostituisce per percorso e toglie")
    func archivioSuFile() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mascamagic-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("documenti.json")

        let index = DocumentIndex(fileURL: url)
        #expect(await index.all().isEmpty)
        try await index.add(record("Uno", text: "primo"))
        try await index.add(record("Due"))
        try await index.add(record("Uno", text: "secondo"))

        let reread = DocumentIndex(fileURL: url)
        let all = await reread.all()
        #expect(all.count == 2)
        #expect(all.first { $0.title == "Uno" }?.text == "secondo")

        try await reread.remove(paths: ["/tmp/Uno.pdf"])
        #expect(await DocumentIndex(fileURL: url).all().map(\.title) == ["Due"])
    }

    @Test("Un archivio rovinato vale come vuoto")
    func archivioRovinato() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mascamagic-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("non è json".utf8).write(to: url)
        #expect(await DocumentIndex(fileURL: url).all().isEmpty)
    }

    @Test("Il testo troppo lungo viene tagliato")
    func testoTagliato() {
        let long = String(repeating: "a", count: DocumentRecord.maxTextLength + 50)
        #expect(record("Lungo", text: long).text.count == DocumentRecord.maxTextLength)
    }
}

@Suite("Ricomposizione del testo dei PDF")
struct TextReflowTests {
    @Test("Le righe piene si uniscono, quella corta chiude il paragrafo")
    func righeUnite() {
        let text = """
        Questa è una riga lunga che arriva fino al margine destro
        e continua nella riga dopo, anche lei piena fino al margine
        poi finisce.
        Secondo paragrafo corto.
        """
        #expect(TextReflow.paragraphs(from: text) == """
        Questa è una riga lunga che arriva fino al margine destro e continua nella riga dopo, anche lei piena fino al margine poi finisce.
        Secondo paragrafo corto.
        """)
    }

    @Test("Il trattino a fine riga ricompone la parola")
    func trattino() {
        let text = "Una riga piena che termina con una parola spez-\nzata dal margine della pagina stampata qui\nfine."
        #expect(TextReflow.paragraphs(from: text)
            == "Una riga piena che termina con una parola spezzata dal margine della pagina stampata qui fine.")
    }

    @Test("Il piano dice riga per riga come ricomporre")
    func piano() {
        let lines = [
            "Una riga piena che termina con una parola spez-",
            "zata dal margine della pagina stampata qui",
            "fine.",
            "",
            "Titolo",
        ]
        #expect(TextReflow.plan(for: lines) == [.start, .joinDroppingHyphen, .joinWithSpace, .skip, .start])
        #expect(TextReflow.plan(for: ["Voce uno", "Voce due"]) == [.start, .start])
    }

    @Test("Le righe vuote separano i paragrafi e il testo vuoto resta vuoto")
    func righeVuote() {
        #expect(TextReflow.paragraphs(from: "Titolo\n\n\nVoce uno\r\nVoce due") == "Titolo\nVoce uno\nVoce due")
        #expect(TextReflow.paragraphs(from: " \n \n") == "")
    }
}
