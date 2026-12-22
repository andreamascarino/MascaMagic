#if canImport(ImageIO) && canImport(AppKit)
import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Conversione delle pagine in CGImage e scrittura su disco: JPG con ImageIO, PDF con PDFKit.
/// Disponibile solo su macOS; il resto del pacchetto non dipende da questo file.
public enum PageExporter {
    /// Crea un CGImage da una pagina, raw o già codificata.
    public static func cgImage(from page: ScannedPage) throws(ScanError) -> CGImage {
        var image = try decodedImage(from: page)
        if let lines = page.validLineCount, lines > 0, lines < image.height,
           let cropped = image.cropping(to: CGRect(x: 0, y: 0, width: image.width, height: lines)) {
            image = cropped
        }
        guard page.quarterTurns % 4 != 0 else { return image }
        guard let rotated = PageCleanup.rotated(image, quarterTurns: page.quarterTurns) else {
            throw .io("impossibile ruotare la pagina \(page.index + 1)")
        }
        return rotated
    }

    /// Pagina come la vede l'utente: ripulita, raddrizzata, girata come ha chiesto e nel modo colore scelto.
    public static func finishedImage(from page: ScannedPage, mode: ColorMode) throws(ScanError) -> CGImage {
        try finishedPage(from: page, mode: mode).image
    }

    /// Come `finishedImage`, anche in formato ridotto per lo schermo (`maxDimension`, lato lungo in pixel).
    /// La pulizia lavora sul foglio com'è uscito dallo scanner, quindi prima del giro chiesto dall'utente.
    public static func finishedPage(
        from page: ScannedPage, mode: ColorMode, maxDimension: Int? = nil
    ) throws(ScanError) -> (image: CGImage, cutAtTop: Bool) {
        var straight = page
        straight.quarterTurns = 0
        let full = try cgImage(from: straight)
        let source = maxDimension.flatMap { PageCleanup.downscaled(full, to: $0) } ?? full
        let resolution = Double(page.resolution) * Double(source.width) / Double(max(full.width, 1))
        let cleaned = PageCleanup.cleaned(
            source, correction: PageCleanup.analyze(full, tilt: page.manualTilt, corrections: page.corrections),
            resolution: resolution, fromFeeder: page.fromFeeder, paper: page.corrections.cleansEdges ? page.paperSize : nil
        )
        let kept = page.crop.flatMap { PageCleanup.cropped(cleaned.image, to: $0) } ?? cleaned.image
        guard let turned = PageCleanup.rotated(kept, quarterTurns: page.quarterTurns) else {
            throw .io("impossibile ruotare la pagina \(page.index + 1)")
        }
        return (try ColorConversion.convert(turned, to: mode), page.crop == nil && cleaned.cutAtTop)
    }

    private static func decodedImage(from page: ScannedPage) throws(ScanError) -> CGImage {
        switch page.image {
        case let .encoded(data, _):
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw .protocolViolation("immagine codificata non leggibile")
            }
            return image
        case let .raw(raw):
            let space: CGColorSpace? = switch raw.layout {
            case .gray8: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)
            case .rgb8: CGColorSpace(name: CGColorSpace.sRGB)
            }
            guard let space,
                  let provider = CGDataProvider(data: raw.pixels as CFData),
                  let image = CGImage(
                      width: raw.width,
                      height: raw.height,
                      bitsPerComponent: 8,
                      bitsPerPixel: 8 * raw.layout.bytesPerPixel,
                      bytesPerRow: raw.bytesPerRow,
                      space: space,
                      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                      provider: provider,
                      decode: nil,
                      shouldInterpolate: true,
                      intent: .defaultIntent
                  ) else {
                throw .io("impossibile creare l'immagine \(raw.width)×\(raw.height)")
            }
            return image
        }
    }

    /// JPG di una pagina, con DPI nei metadati.
    public static func jpegData(for page: ScannedPage, quality: Double) throws(ScanError) -> Data {
        try jpegData(for: try cgImage(from: page), resolution: page.resolution, quality: quality)
    }

    private static func jpegData(for image: CGImage, resolution: Int, quality: Double) throws(ScanError) -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw .io("impossibile creare il JPG")
        }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
            kCGImagePropertyDPIWidth: resolution,
            kCGImagePropertyDPIHeight: resolution,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw .io("scrittura JPG non riuscita") }
        return data as Data
    }

    /// Firma nei PDF scritti dall'app: il loro testo viene dal riconoscimento, non da un programma di scrittura.
    public static let pdfCreator = "MascaMagic - scansione"

    /// PDF con una pagina per scansione, alle dimensioni fisiche reali. Il testo riconosciuto finisce
    /// sotto l'immagine, invisibile: il PDF si può cercare, selezionare e copiare.
    /// Le pagine si elaborano una alla volta, così molti fogli non riempiono la memoria.
    static func pdfData(
        for pages: [ScannedPage], quality: Double, pureBlack: Bool = false, text: [ScannedPage.ID: [RecognizedLine]],
        image: (ScannedPage) throws -> CGImage
    ) throws -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: nil, [kCGPDFContextCreator: pdfCreator] as CFDictionary) else {
            throw ScanError.io("impossibile creare il PDF")
        }
        for page in pages {
            try autoreleasepool {
                let source = try image(page)
                let embedded: CGImage
                if pureBlack {
                    // Un bit per punto, compresso senza perdita: molto più leggero di un JPEG.
                    embedded = try ColorConversion.oneBit(source)
                } else {
                    let jpeg = try jpegData(for: source, resolution: page.resolution, quality: quality)
                    // Il JPEG passa nel PDF così com'è, senza essere ricompresso.
                    guard let provider = CGDataProvider(data: jpeg as CFData),
                          let image = CGImage(
                              jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                          ) else {
                        throw ScanError.io("impossibile creare la pagina PDF \(page.index + 1)")
                    }
                    embedded = image
                }
                let dpi = Double(max(page.resolution, 1))
                var box = CGRect(x: 0, y: 0, width: Double(source.width) * 72 / dpi, height: Double(source.height) * 72 / dpi)
                let boxData = NSData(bytes: &box, length: MemoryLayout<CGRect>.size)
                context.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
                context.draw(embedded, in: box)
                for line in text[page.id] ?? [] { drawInvisible(line, in: box, context: context) }
                context.endPDFPage()
            }
        }
        context.closePDF()
        return data as Data
    }

    /// Scrive una riga invisibile larga quanto quella stampata.
    private static func drawInvisible(_ line: RecognizedLine, in page: CGRect, context: CGContext) {
        let height = line.height * page.height, width = line.width * page.width
        guard !line.text.isEmpty, height > 0.5, width > 0.5 else { return }
        let font = NSFont(name: "Helvetica", size: height * 0.8) ?? NSFont.systemFont(ofSize: height * 0.8)
        let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: line.text, attributes: [.font: font]))
        let natural = CTLineGetTypographicBounds(ctLine, nil, nil, nil)
        guard natural > 0 else { return }
        context.saveGState()
        context.setTextDrawingMode(.invisible)
        context.translateBy(x: line.x * page.width, y: (line.y + line.height * 0.2) * page.height)
        context.scaleBy(x: width / natural, y: 1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(ctLine, context)
        context.restoreGState()
    }

    /// Scrive le pagine secondo le impostazioni e restituisce i file creati.
    /// - JPG: una pagina → `url`; più pagine → `nome-1.jpg`, `nome-2.jpg`, …
    /// - PDF multipagina → un solo file; altrimenti un PDF per pagina con la stessa regola dei nomi.
    /// - `finished`: ripulisce le pagine e le porta nel modo colore scelto (`finishedImage`).
    /// - `text`: testo riconosciuto pagina per pagina, per rendere cercabile il PDF.
    @discardableResult
    public static func write(
        _ pages: [ScannedPage], settings: ScanSettings, finished: Bool = false,
        text: [ScannedPage.ID: [RecognizedLine]] = [:], to url: URL
    ) throws(ScanError) -> [URL] {
        guard !pages.isEmpty else { throw .io("nessuna pagina da salvare") }
        func image(_ page: ScannedPage) throws -> CGImage {
            finished ? try finishedImage(from: page, mode: settings.colorMode) : try cgImage(from: page)
        }
        func writePDF(_ pages: [ScannedPage], to target: URL) throws {
            try pdfData(
                for: pages, quality: settings.jpegQuality, pureBlack: finished && settings.colorMode == .blackAndWhite,
                text: text, image: image
            ).write(to: target, options: .atomic)
        }
        do {
            switch settings.outputFormat {
            case .jpeg:
                let targets = destinations(for: url, count: pages.count, ext: "jpg")
                for (page, target) in zip(pages, targets) {
                    try autoreleasepool {
                        try jpegData(for: image(page), resolution: page.resolution, quality: settings.jpegQuality)
                            .write(to: target, options: .atomic)
                    }
                }
                return targets
            case .pdf:
                if settings.multipagePDF || pages.count == 1 {
                    let target = url.pathExtension.lowercased() == "pdf" ? url : url.appendingPathExtension("pdf")
                    try writePDF(pages, to: target)
                    return [target]
                }
                let targets = destinations(for: url, count: pages.count, ext: "pdf")
                for (page, target) in zip(pages, targets) {
                    try writePDF([page], to: target)
                }
                return targets
            }
        } catch let error as ScanError {
            throw error
        } catch {
            throw .io(error.localizedDescription)
        }
    }

    static func destinations(for url: URL, count: Int, ext: String) -> [URL] {
        let base = url.pathExtension.isEmpty ? url : url.deletingPathExtension()
        guard count > 1 else { return [base.appendingPathExtension(ext)] }
        let folder = base.deletingLastPathComponent()
        let name = base.lastPathComponent
        return (1...count).map { folder.appendingPathComponent("\(name)-\($0)").appendingPathExtension(ext) }
    }
}
#endif
