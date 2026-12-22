import Testing
@testable import MascaMagicCore

@Suite("Pulizia automatica delle pagine")
struct PageCleanupTests {
    /// Pagina 100 × 140 di carta grigio chiaro con qualche riga di inchiostro.
    private func page(paper: UInt8 = 225, ink: UInt8 = 40) -> [UInt8] {
        var gray = [UInt8](repeating: paper, count: 100 * 140)
        for y in stride(from: 30, to: 110, by: 10) { for x in 15..<85 where x % 3 == 0 { gray[y * 100 + x] = ink } }
        return gray
    }

    @Test("carta grigiastra: diventa bianca, l'inchiostro nero, i bordi restano")
    func livelli() {
        let correction = PageCleanup.analyze(gray: page(), width: 100, height: 140)
        #expect(!correction.cropsEdges)
        #expect(correction.levelTable[225] == 255)
        #expect(correction.levelTable[40] == 0)
    }

    @Test("strisce nere sottili ai bordi: tolte solo sul lato giusto")
    func bordi() {
        var gray = page()
        for y in 0..<140 { for x in 97..<100 { gray[y * 100 + x] = 10 } }
        for y in 0..<4 { for x in 0..<100 { gray[y * 100 + x] = 10 } }
        let correction = PageCleanup.analyze(gray: gray, width: 100, height: 140)
        #expect(correction.right == 0.04)
        #expect(correction.top == 5.0 / 140)
        #expect(correction.left == 0)
        #expect(correction.bottom == 0)
    }

    @Test("zona scura larga: è contenuto, non si taglia")
    func fasciaLarga() {
        var gray = page()
        for y in 0..<20 { for x in 0..<100 { gray[y * 100 + x] = 10 } }
        #expect(!PageCleanup.analyze(gray: gray, width: 100, height: 140).cropsEdges)
    }

    @Test("fotografia senza carta riconoscibile, pagina bianca e dati insufficienti")
    func casiNeutri() {
        let photo = (0..<14_000).map { UInt8($0 * 7 % 256) }
        #expect(PageCleanup.analyze(gray: photo, width: 100, height: 140) == .none)
        let blank = PageCleanup.analyze(gray: [UInt8](repeating: 255, count: 14_000), width: 100, height: 140)
        #expect(blank.black == 0)
        #expect(!blank.cropsEdges)
        #expect(PageCleanup.analyze(gray: [1, 2], width: 100, height: 140) == .none)
    }

    @Test("impostazioni automatiche: restano sorgente, colore e formato")
    func automatiche() {
        let old = ScanSettings(source: .feeder, colorMode: .blackAndWhite, resolution: 600, paperSize: .legal,
                               outputFormat: .jpeg, jpegQuality: 0.3, multipagePDF: false)
        let auto = old.automatic
        #expect(auto == ScanSettings(source: .feeder, colorMode: .grayscale, resolution: 200, outputFormat: .jpeg))
        #expect(ScanSettings().automatic.resolution == 300)
        let caps = ScannerCapabilities(sources: [.flatbed, .feeder], resolutions: [75, 150, 300, 600])
        #expect(auto.adapted(to: caps).resolution == 150)
    }
}
