#if canImport(ImageIO) && canImport(PDFKit) && canImport(AppKit)
import Foundation
import PDFKit
import Testing
@testable import MascaMagicCore

@Suite("Esportazione JPG e PDF")
struct PageExporterTests {
    private func pages(_ count: Int, mode: ColorMode = .color) throws -> [ScannedPage] {
        try (0..<count).map { index in
            let raw = try TestPattern.make(paper: .a5, dpi: 50, colorMode: mode, pageNumber: index + 1)
            return ScannedPage(index: index, image: .raw(raw), resolution: 50)
        }
    }

    private func tempDir() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("mascamagic-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("JPG: inizia con FFD8 e conserva le dimensioni")
    func jpeg() throws {
        let page = try pages(1, mode: .grayscale)[0]
        let data = try PageExporter.jpegData(for: page, quality: 0.8)
        #expect(data.prefix(2) == Data([0xFF, 0xD8]))
        let decoded = try PageExporter.cgImage(from: ScannedPage(index: 0, image: .encoded(data, .jpeg), resolution: 50))
        #expect(decoded.width == PaperSize.a5.pixels(atDPI: 50).width)
    }

    @Test("validLineCount ritaglia l'altezza dichiarata")
    func cropsToValidLines() throws {
        let raw = try TestPattern.make(paper: .a5, dpi: 50, colorMode: .color, pageNumber: 1)
        let image = try PageExporter.cgImage(from: ScannedPage(index: 0, image: .raw(raw), resolution: 50, validLineCount: 100))
        #expect(image.height == 100)
        #expect(image.width == raw.width)
    }

    @Test("PDF multipagina: un file con tre pagine A5")
    func multipagePDF() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let urls = try PageExporter.write(try pages(3), settings: ScanSettings(outputFormat: .pdf, multipagePDF: true), to: dir.appendingPathComponent("scansione.pdf"))
        #expect(urls.count == 1)
        let document = try #require(PDFDocument(url: urls[0]))
        #expect(document.pageCount == 3)
        let box = try #require(document.page(at: 0)).bounds(for: .mediaBox)
        #expect(abs(box.width - 148 / 25.4 * 72) < 2)
    }

    @Test("pagina girata: un quarto di giro in senso orario scambia i lati e porta l'angolo alto a sinistra a destra")
    func rotation() throws {
        var pixels = Data(repeating: 255, count: 40 * 60)
        for y in 0..<10 { for x in 0..<10 { pixels[y * 40 + x] = 0 } }
        let raw = try RawImage(width: 40, height: 60, layout: .gray8, pixels: pixels)
        let page = ScannedPage(index: 0, image: .raw(raw), resolution: 50, quarterTurns: 1)
        let gray = try ColorConversion.grayPixels(of: PageExporter.cgImage(from: page))
        #expect(gray.width == 60 && gray.height == 40)
        #expect(gray.pixels[5 * gray.bytesPerRow + 55] < 50)
        #expect(gray.pixels[5 * gray.bytesPerRow + 5] > 200)
    }

    @Test("foglio storto dal vassoio: raddrizzato e riportato su un A4 intero")
    func straightened() throws {
        // Righe nere inclinate di 2 gradi in senso orario su un foglio a cui mancano 9 mm.
        let slope = tan(2 * Double.pi / 180)
        var pixels = Data(repeating: 235, count: 827 * 1134)
        for y in 0..<1134 {
            for x in 0..<827 {
                let v = Double(y) - Double(x) * slope
                if v > 100, v < 1000, x > 80, x < 740, v.truncatingRemainder(dividingBy: 40) < 12 { pixels[y * 827 + x] = 20 }
            }
        }
        let raw = try RawImage(width: 827, height: 1134, layout: .gray8, pixels: pixels)
        let page = ScannedPage(index: 0, image: .raw(raw), resolution: 100, fromFeeder: true)
        let image = try PageExporter.finishedImage(from: page, mode: .grayscale)
        #expect(image.width == 827 && image.height == 1169)
        let correction = PageCleanup.analyze(image)
        #expect(abs(correction.skew) <= 0.1)
        #expect(!correction.cropsEdges)
    }

    @Test("nero puro: nel PDF un bit per punto, molto più leggero dei grigi")
    func pureBlackPDF() throws {
        var pixels = Data(repeating: 235, count: 800 * 800)
        for y in stride(from: 40, to: 760, by: 24) { for x in 60..<740 where (x / 5) % 3 != 0 { pixels[y * 800 + x] = 40 } }
        let raw = try RawImage(width: 800, height: 800, layout: .gray8, pixels: pixels)
        let page = ScannedPage(index: 0, image: .raw(raw), resolution: 100)
        let bits = try ColorConversion.oneBit(PageExporter.cgImage(from: page))
        #expect(bits.bitsPerPixel == 1)
        let back = try ColorConversion.grayPixels(of: bits)
        #expect(back.pixels[0] == 255)
        #expect(back.pixels[40 * back.bytesPerRow + 66] == 0)
        func size(_ mode: ColorMode) throws -> Int {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
            defer { try? FileManager.default.removeItem(at: url) }
            try PageExporter.write([page], settings: ScanSettings(colorMode: mode, outputFormat: .pdf), finished: true, to: url)
            return try Data(contentsOf: url).count
        }
        #expect(try size(.blackAndWhite) * 2 < size(.grayscale))
    }

    @Test("rotazione a mano: gradi positivi girano in senso orario")
    func manualTilt() throws {
        // Riga nera orizzontale al centro: girata in senso orario, a destra scende.
        var pixels = Data(repeating: 255, count: 400 * 400)
        for y in 196..<204 { for x in 60..<340 { pixels[y * 400 + x] = 0 } }
        let raw = try RawImage(width: 400, height: 400, layout: .gray8, pixels: pixels)
        var page = ScannedPage(index: 0, image: .raw(raw), resolution: 100)
        page.manualTilt = 10
        let gray = try ColorConversion.grayPixels(of: PageExporter.finishedImage(from: page, mode: .grayscale))
        func value(_ x: Int, _ y: Int) -> UInt8 { gray.pixels[y * gray.bytesPerRow + x] }
        #expect(value(300, 218) < 80)
        #expect(value(100, 182) < 80)
        #expect(value(300, 182) > 200)
    }

    @Test("ritaglio dell'utente: resta solo il riquadro, poi si gira")
    func userCrop() throws {
        let raw = try RawImage(width: 400, height: 200, layout: .gray8, pixels: Data(repeating: 255, count: 80_000))
        let crop = PageCrop(left: 0.25, top: 0, right: 0.75, bottom: 0.25)
        let page = ScannedPage(index: 0, image: .raw(raw), resolution: 100, quarterTurns: 1, crop: crop)
        let image = try PageExporter.finishedImage(from: page, mode: .color)
        #expect(image.width == 50 && image.height == 200)
    }

    @Test("PDF cercabile: il testo riconosciuto si ritrova, accenti compresi")
    func searchablePDF() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let page = try pages(1)[0]
        let lines = [
            RecognizedLine(text: "Bolletta della luce", x: 0.1, y: 0.8, width: 0.6, height: 0.04),
            RecognizedLine(text: "perché così è più facile", x: 0.1, y: 0.6, width: 0.7, height: 0.03),
        ]
        let urls = try PageExporter.write([page], settings: ScanSettings(), finished: true, text: [page.id: lines], to: dir.appendingPathComponent("a.pdf"))
        let document = try #require(PDFDocument(url: urls[0]))
        let text = try #require(document.string)
        #expect(text.contains("Bolletta della luce"))
        #expect(text.contains("perché così è più facile"))
        #expect(document.documentAttributes?[PDFDocumentAttribute.creatorAttribute] as? String == PageExporter.pdfCreator)
    }

    @Test("JPG con più pagine: file numerati")
    func numberedJPEGs() throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let urls = try PageExporter.write(try pages(2), settings: ScanSettings(outputFormat: .jpeg), to: dir.appendingPathComponent("doc.jpg"))
        #expect(urls.map(\.lastPathComponent) == ["doc-1.jpg", "doc-2.jpg"])
        #expect(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }
}
#endif
