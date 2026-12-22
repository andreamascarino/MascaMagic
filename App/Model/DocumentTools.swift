import AppKit
import MascaMagicCore
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Errori delle conversioni, con messaggi pronti per l'utente.
enum ConversionError: Error, LocalizedError, Sendable, Equatable {
    case unsupported(String)
    case unreadable(String)
    case noText
    case failed(String)
    /// Serve un'app Apple (Pages, Numbers, Keynote) che su questo Mac non c'è.
    case needsApp(file: String, app: String)
    /// Serve LibreOffice, che su questo Mac non c'è.
    case needsLibreOffice(file: String)
    /// L'utente non ha dato il permesso di comandare l'altra app.
    case automationDenied(app: String)

    var errorDescription: String? {
        switch self {
        case let .unsupported(name):
            "Non so convertire «\(name)». Vanno bene foto, PDF, documenti di Word, Pages, OpenOffice e WordCraft, "
                + "tabelle, presentazioni, testi e pagine web salvate. "
                + "Per gli altri file, aprili con il loro programma e scegli Archivio › Stampa › Salva come PDF."
        case let .unreadable(name): "Non riesco a leggere «\(name)»."
        case .noText: "In questo PDF non ho trovato testo da recuperare."
        case let .failed(detail): "Conversione non riuscita: \(detail)"
        case let .needsApp(file, app):
            "Per convertire «\(file)» serve \(app), che su questo Mac non c'è. Si scarica gratis dall'App Store."
        case let .needsLibreOffice(file):
            "Per convertire «\(file)» serve LibreOffice, che su questo Mac non c'è. "
                + "È gratuito e si scarica da libreoffice.org."
        case let .automationDenied(app):
            "Manca il permesso di usare \(app). Apri Impostazioni di Sistema › Privacy e sicurezza › Automazione, "
                + "attiva \(app) sotto il nome di questa app e riprova."
        }
    }
}

/// Riconoscimento del testo stampato con Vision (italiano e inglese).
enum TextRecognizer {
    nonisolated static func text(in image: CGImage) -> String {
        lines(in: image).map(\.text).joined(separator: "\n")
    }

    /// Righe riconosciute con la loro posizione nella pagina.
    nonisolated static func lines(in image: CGImage) -> [RecognizedLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["it-IT", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let box = observation.boundingBox
            return RecognizedLine(
                text: text, x: Double(box.minX), y: Double(box.minY), width: Double(box.width), height: Double(box.height)
            )
        }
    }
}

/// Legge in secondo piano il testo delle pagine scansionate, una alla volta, per i PDF cercabili.
actor PageTextReader {
    func lines(of page: ScannedPage) -> [RecognizedLine] {
        guard !Task.isCancelled else { return [] }
        return autoreleasepool {
            guard let image = try? PageExporter.finishedImage(from: page, mode: .grayscale) else { return [] }
            return TextRecognizer.lines(in: image)
        }
    }
}

/// Estrae il testo da un file salvato (PDF o immagine) per l'archivio della ricerca.
enum TextExtractor {
    struct Extracted: Sendable {
        var text: String
        var pageCount: Int
    }

    /// Sotto questa lunghezza il testo proprio di una pagina PDF non basta: si passa al riconoscimento.
    static let minimumOwnText = 20

    nonisolated static func extract(from url: URL, maxPages: Int = 20) -> Extracted {
        if url.pathExtension.lowercased() == "pdf", let document = PDFDocument(url: url) {
            var parts: [String] = []
            for index in 0..<min(document.pageCount, maxPages) {
                guard let page = document.page(at: index) else { continue }
                parts.append(text(of: page))
            }
            return Extracted(text: parts.joined(separator: "\n"), pageCount: max(document.pageCount, 1))
        }
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            return Extracted(text: TextRecognizer.text(in: image), pageCount: 1)
        }
        return Extracted(text: "", pageCount: 1)
    }

    /// Testo di una pagina: quello del PDF se c'è, altrimenti quello riconosciuto dall'immagine.
    nonisolated static func text(of page: PDFPage) -> String {
        let own = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if own.count >= minimumOwnText { return own }
        guard let image = image(of: page) else { return own }
        let recognized = TextRecognizer.text(in: image)
        return recognized.count > own.count ? recognized : own
    }

    /// Disegna la pagina su fondo bianco, con il lato lungo di `maxDimension` pixel.
    nonisolated static func image(of page: PDFPage, maxDimension: CGFloat = 2200) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = maxDimension / max(bounds.width, bounds.height)
        let width = max(1, Int((bounds.width * scale).rounded()))
        let height = max(1, Int((bounds.height * scale).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.minX, y: -bounds.minY)
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }
}

/// Conversioni: qualsiasi documento leggibile da macOS verso PDF, e da PDF a testo per Word.
enum DocumentConverter {
    /// A4 in punti tipografici.
    static let pageSize = NSSize(width: 595, height: 842)
    static let margin: CGFloat = 56

    /// Tipi di documento accettati oltre a foto e PDF: testi che macOS legge da solo e documenti
    /// che passano da Pages, Numbers, Keynote o LibreOffice (elenco in `ConversionFormats`).
    static var textDocumentTypes: [UTType] {
        let byExtension = ConversionFormats.documentExtensions.compactMap { UTType(filenameExtension: $0) }
        return [.rtf, .rtfd, .plainText, .html, .webArchive] + byExtension
    }

    /// Tipi accettati per «Fai diventare PDF».
    static var pdfSourceTypes: [UTType] { [.image, .pdf] + textDocumentTypes }

    private static func contentType(of url: URL) -> UTType? {
        UTType(filenameExtension: url.pathExtension.lowercased())
    }

    private static func isPageSource(_ url: URL) -> Bool {
        guard let type = contentType(of: url) else { return false }
        return type.conforms(to: .image) || type.conforms(to: .pdf)
    }

    // MARK: Verso PDF

    /// Crea un PDF da uno o più file. Più file insieme diventano un solo PDF, nell'ordine dato.
    nonisolated static func makePDF(from sources: [URL], to destination: URL) async throws(ConversionError) {
        guard let first = sources.first else { throw ConversionError.failed("nessun documento scelto.") }
        if sources.allSatisfy(isPageSource) {
            try mergePages(of: sources, to: destination)
            return
        }
        if sources.count == 1 {
            try await convertDocument(first, to: destination)
            return
        }
        // Più documenti: ognuno diventa un PDF provvisorio, poi le pagine si accodano.
        let manager = FileManager.default
        let folder = destination.deletingLastPathComponent().appendingPathComponent("parti", isDirectory: true)
        defer { try? manager.removeItem(at: folder) }
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw ConversionError.failed(error.localizedDescription)
        }
        var pieces: [URL] = []
        for (index, source) in sources.enumerated() {
            if isPageSource(source) {
                pieces.append(source)
            } else {
                let piece = folder.appendingPathComponent("\(index).pdf")
                try await convertDocument(source, to: piece)
                pieces.append(piece)
            }
        }
        try mergePages(of: pieces, to: destination)
    }

    /// Porta in PDF un documento che non è né una foto né un PDF, per la strada adatta alla sua estensione.
    nonisolated private static func convertDocument(
        _ source: URL, to destination: URL
    ) async throws(ConversionError) {
        switch ConversionFormats.route(forExtension: source.pathExtension) {
        case let .text(plain):
            try await printTextDocument(at: source, to: destination, plain: plain)
        case let .iWork(app):
            try await ExternalConverter.exportWithIWork(app, source: source, to: destination)
        case .libreOffice:
            try await ExternalConverter.convertWithLibreOffice(source: source, to: destination)
        case nil:
            // Estensione fuori elenco: vale ancora il tipo che macOS le attribuisce.
            guard let type = contentType(of: source) else {
                throw ConversionError.unsupported(source.lastPathComponent)
            }
            if [UTType.rtf, .rtfd, .html, .webArchive].contains(where: { type.conforms(to: $0) }) {
                try await printTextDocument(at: source, to: destination, plain: false)
            } else if type.conforms(to: .plainText) {
                try await printTextDocument(at: source, to: destination, plain: true)
            } else {
                throw ConversionError.unsupported(source.lastPathComponent)
            }
        }
    }

    /// Foto e PDF: ogni foto diventa una pagina A4, le pagine dei PDF si accodano così come sono.
    nonisolated private static func mergePages(of sources: [URL], to destination: URL) throws(ConversionError) {
        let output = PDFDocument()
        for source in sources {
            if contentType(of: source)?.conforms(to: .pdf) == true {
                guard let document = PDFDocument(url: source) else {
                    throw ConversionError.unreadable(source.lastPathComponent)
                }
                for index in 0..<document.pageCount {
                    if let page = document.page(at: index)?.copy() as? PDFPage {
                        output.insert(page, at: output.pageCount)
                    }
                }
            } else {
                guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
                      let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil),
                      let page = PDFPage(image: NSImage(cgImage: image, size: fittedSize(for: image))) else {
                    throw ConversionError.unreadable(source.lastPathComponent)
                }
                output.insert(page, at: output.pageCount)
            }
        }
        guard output.pageCount > 0, output.write(to: destination) else {
            throw ConversionError.failed("non riesco a scrivere il PDF.")
        }
    }

    /// Misura della pagina per una foto: il lato lungo coincide con quello dell'A4.
    nonisolated private static func fittedSize(for image: CGImage) -> NSSize {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let scale = pageSize.height / max(width, height)
        return NSSize(width: width * scale, height: height * scale)
    }

    /// Documenti di testo: macOS li legge, poi si impaginano in A4 come farebbe la stampa.
    @MainActor
    private static func printTextDocument(
        at source: URL, to destination: URL, plain: Bool
    ) throws(ConversionError) {
        let text: NSAttributedString
        do {
            // Markdown e LaTeX si stampano così come sono scritti, senza interpretarli.
            let options: [NSAttributedString.DocumentReadingOptionKey: Any] =
                plain ? [.documentType: NSAttributedString.DocumentType.plain] : [:]
            text = try NSAttributedString(url: source, options: options, documentAttributes: nil)
        } catch {
            throw ConversionError.unreadable(source.lastPathComponent)
        }
        let info = NSPrintInfo()
        info.paperSize = pageSize
        info.topMargin = margin
        info.bottomMargin = margin
        info.leftMargin = margin
        info.rightMargin = margin
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.jobDisposition = .save
        info.dictionary().setObject(destination, forKey: NSPrintInfo.AttributeKey.jobSavingURL.rawValue as NSString)

        let width = pageSize.width - margin * 2
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: pageSize.height - margin * 2))
        // Aspetto chiaro fisso: con il Mac in modalità scura il testo senza colore uscirebbe bianco.
        view.appearance = NSAppearance(named: .aqua)
        view.drawsBackground = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.textStorage?.setAttributedString(text)
        if let container = view.textContainer {
            view.layoutManager?.ensureLayout(for: container)
        }
        view.sizeToFit()

        let operation = NSPrintOperation(view: view, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        guard operation.run(), FileManager.default.fileExists(atPath: destination.path) else {
            throw ConversionError.failed("non riesco a impaginare «\(source.lastPathComponent)».")
        }
    }

    // MARK: Da PDF a Word

    /// Recupera il testo del PDF e lo scrive in un .docx. Dalle pagine con testo vero conserva grassetti,
    /// corsivi, dimensioni dei caratteri e a capo; dalle pagine scansionate recupera solo il testo.
    /// Immagini, tabelle, colonne e colori non si conservano.
    nonisolated static func makeWord(from source: URL, to destination: URL) async throws(ConversionError) {
        guard let document = PDFDocument(url: source), !document.isLocked else {
            throw ConversionError.unreadable(source.lastPathComponent)
        }
        // Nelle nostre scansioni il testo è quello riconosciuto: le sue misure non sono quelle dell'originale.
        let isOwnScan = document.documentAttributes?[PDFDocumentAttribute.creatorAttribute] as? String == PageExporter.pdfCreator
        let result = NSMutableAttributedString()
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let text = isOwnScan ? plain(TextReflow.paragraphs(from: page.string ?? "")) : wordText(of: page)
            guard text.length > 0 else { continue }
            if result.length > 0 { result.append(plain("\n\n")) }
            result.append(text)
        }
        guard result.length > 0 else { throw ConversionError.noText }
        do {
            let data = try result.data(
                from: NSRange(location: 0, length: result.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            )
            try data.write(to: destination, options: .atomic)
        } catch {
            throw ConversionError.failed(error.localizedDescription)
        }
    }

    static let baseFontSize: CGFloat = 12

    /// Carattere per Word: Helvetica nelle quattro varianti, presente su ogni Mac e sostituito bene da Word.
    nonisolated private static func wordFont(size: CGFloat, bold: Bool, italic: Bool) -> NSFont {
        let name = switch (bold, italic) {
        case (true, true): "Helvetica-BoldOblique"
        case (true, false): "Helvetica-Bold"
        case (false, true): "Helvetica-Oblique"
        case (false, false): "Helvetica"
        }
        return NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size)
    }

    nonisolated private static func plain(_ string: String) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: wordFont(size: baseFontSize, bold: false, italic: false)])
    }

    nonisolated private static func isBold(_ font: NSFont) -> Bool {
        if font.fontDescriptor.symbolicTraits.contains(.bold) { return true }
        let name = font.fontName.lowercased()
        return ["bold", "black", "heavy"].contains { name.contains($0) }
    }

    nonisolated private static func isItalic(_ font: NSFont) -> Bool {
        if font.fontDescriptor.symbolicTraits.contains(.italic) { return true }
        let name = font.fontName.lowercased()
        return name.contains("italic") || name.contains("oblique")
    }

    /// Testo di una pagina pronto per Word: formattato se il PDF ha testo vero, semplice se va riconosciuto.
    nonisolated private static func wordText(of page: PDFPage) -> NSAttributedString {
        if let rich = page.attributedString,
           rich.string.trimmingCharacters(in: .whitespacesAndNewlines).count >= TextExtractor.minimumOwnText {
            return formatted(rich)
        }
        return plain(TextReflow.paragraphs(from: TextExtractor.text(of: page)))
    }

    /// Ricompone i paragrafi tenendo per ogni pezzo grassetto, corsivo e dimensione del carattere.
    /// Prima di un'etichetta in grassetto che segue testo normale lascia una riga vuota, come nell'originale.
    nonisolated private static func formatted(_ source: NSAttributedString) -> NSAttributedString {
        let whole = source.string as NSString
        let blanks = CharacterSet.whitespacesAndNewlines
        var ranges: [NSRange] = []
        var location = 0
        while location < whole.length {
            let line = whole.lineRange(for: NSRange(location: location, length: 0))
            var start = line.location
            var end = NSMaxRange(line)
            while start < end, let scalar = Unicode.Scalar(whole.character(at: start)), blanks.contains(scalar) { start += 1 }
            while end > start, let scalar = Unicode.Scalar(whole.character(at: end - 1)), blanks.contains(scalar) { end -= 1 }
            ranges.append(NSRange(location: start, length: end - start))
            location = NSMaxRange(line)
        }
        let plan = TextReflow.plan(for: ranges.map { whole.substring(with: $0) })

        let result = NSMutableAttributedString()
        var previousStartedBold = false
        for (range, join) in zip(ranges, plan) {
            if join == .skip { continue }
            let piece = NSMutableAttributedString(attributedString: source.attributedSubstring(from: range))
            let full = NSRange(location: 0, length: piece.length)
            var runs: [(range: NSRange, font: NSFont)] = []
            piece.enumerateAttribute(.font, in: full, options: []) { value, runRange, _ in
                let original = value as? NSFont
                let size = min(max(original?.pointSize ?? baseFontSize, 7), 48)
                let font = wordFont(
                    size: size,
                    bold: original.map(isBold) ?? false,
                    italic: original.map(isItalic) ?? false
                )
                runs.append((runRange, font))
            }
            for run in runs { piece.setAttributes([.font: run.font], range: run.range) }
            let startsBold = runs.first.map { isBold($0.font) } ?? false

            switch join {
            case .skip:
                break
            case .start:
                if result.length > 0 {
                    result.append(plain(startsBold && !previousStartedBold ? "\n\n" : "\n"))
                }
                previousStartedBold = startsBold
                result.append(piece)
            case .joinWithSpace:
                result.append(NSAttributedString(string: " ", attributes: [.font: runs.first?.font ?? wordFont(size: baseFontSize, bold: false, italic: false)]))
                result.append(piece)
            case .joinDroppingHyphen:
                if result.length > 0 { result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1)) }
                result.append(piece)
            }
        }
        return result
    }
}

/// Archivio dei documenti salvati dall'app, usato dalla ricerca.
final class DocumentLibrary: Sendable {
    let index: DocumentIndex

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = support.appendingPathComponent("MascaMagic", isDirectory: true)
        // L'app si chiamava MascaScan: l'archivio creato con il vecchio nome si porta nella cartella nuova.
        let oldFolder = support.appendingPathComponent("MascaScan", isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path),
           FileManager.default.fileExists(atPath: oldFolder.path) {
            try? FileManager.default.moveItem(at: oldFolder, to: folder)
        }
        index = DocumentIndex(fileURL: folder.appendingPathComponent("documenti.json"))
    }

    /// Legge il testo dei file appena salvati e li aggiunge all'archivio. Gira fuori dal main actor.
    nonisolated func register(_ files: [URL], origin: DocumentRecord.Origin) async {
        for file in files {
            let extracted = TextExtractor.extract(from: file)
            let record = DocumentRecord(
                path: file.path,
                title: file.deletingPathExtension().lastPathComponent,
                date: Date(),
                pageCount: extracted.pageCount,
                origin: origin,
                text: extracted.text
            )
            try? await index.add(record)
        }
    }

    /// Cerca tra i documenti che esistono ancora; quelli spostati o cancellati escono dall'archivio.
    nonisolated func search(_ query: String, since: Date?) async -> [DocumentRecord] {
        let all = await index.all()
        let missing = Set(all.filter { !FileManager.default.fileExists(atPath: $0.path) }.map(\.path))
        if !missing.isEmpty { try? await index.remove(paths: missing) }
        return DocumentSearch.search(all.filter { !missing.contains($0.path) }, query: query, since: since)
    }
}
