import Foundation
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

    /// Pagina 500 × 700 con righe di «parole» inclinate di `degrees` in senso orario.
    private func text(tilted degrees: Double, sideways: Bool = false) -> [UInt8] {
        let slope = tan(degrees * .pi / 180)
        var gray = [UInt8](repeating: 240, count: 500 * 700)
        for y in 0..<700 {
            for x in 0..<500 {
                // Coordinate sul foglio dritto.
                let u = Double(x) + Double(y) * slope, v = Double(y) - Double(x) * slope
                let (along, across) = sideways ? (v, u) : (u, v)
                guard along > 60, along < 440, across > 60, across < 440 else { continue }
                if across.truncatingRemainder(dividingBy: 20) < 8, along.truncatingRemainder(dividingBy: 47) < 36 { gray[y * 500 + x] = 30 }
            }
        }
        return gray
    }

    @Test("foglio storto: inclinazione misurata col segno giusto, dritto e di traverso compresi", arguments: [-13.0, -5.7, -3.2, -1.0, 0, 1.1, 4.0, 9.5])
    func inclinazione(gradi: Double) {
        for sideways in [false, true] {
            let found = PageCleanup.analyze(gray: text(tilted: gradi, sideways: sideways), width: 500, height: 700).skew
            #expect(abs(found - gradi) <= 0.25, "di traverso: \(sideways), trovato \(found)")
        }
    }

    @Test("foglio molto storto: spostato quanto basta perché niente esca dal bordo")
    func spostamento() {
        #expect(PageCleanup.analyze(gray: text(tilted: 1.1), width: 500, height: 700).shiftX == 0)
        // Blocco di testo vicino all'angolo in alto a destra: raddrizzando finirebbe oltre il bordo alto.
        let slope = tan(8 * Double.pi / 180)
        var gray = [UInt8](repeating: 240, count: 500 * 700)
        for y in 0..<700 {
            for x in 180..<495 {
                let v = Double(y) - Double(x) * slope
                if v > -60, v < 200, (v + 60).truncatingRemainder(dividingBy: 20) > 11 { gray[y * 500 + x] = 30 }
            }
        }
        let correction = PageCleanup.analyze(gray: gray, width: 500, height: 700)
        #expect(abs(correction.skew - 8) <= 0.25)
        #expect(correction.shiftY > 0)
        #expect(correction.shiftY < 0.15)
    }

    @Test("rotazione a mano: si somma a quella automatica, vale anche senza carta riconosciuta")
    func aMano() {
        let page = text(tilted: 4)
        let automatic = PageCleanup.analyze(gray: page, width: 500, height: 700).skew
        #expect(abs(PageCleanup.analyze(gray: page, width: 500, height: 700, tilt: 1.5).skew - (automatic - 1.5)) < 1e-9)
        let dark = [UInt8](repeating: 100, count: 350_000)
        #expect(PageCleanup.analyze(gray: dark, width: 500, height: 700, tilt: -20).skew == 20)
        #expect(ScannedPage.limitedTilt(0.05) == 0)
        #expect(ScannedPage.limitedTilt(-90) == -ScannedPage.maxManualTilt)
    }

    @Test("correzioni spente: niente raddrizzamento, bordi e livelli; la rotazione a mano resta")
    func spente() {
        var page = text(tilted: 4)
        for y in 0..<700 { for x in 0..<8 { page[y * 500 + x] = 0 } }
        let on = PageCleanup.analyze(gray: page, width: 500, height: 700)
        #expect(on.skew != 0 && on.left > 0 && on.changesLevels)
        let off = PageCleanup.analyze(
            gray: page, width: 500, height: 700, tilt: 2,
            corrections: PageCorrections(straightens: false, cleansEdges: false, brightens: false)
        )
        #expect(off.skew == -2 && !off.cropsEdges && !off.changesLevels)
    }

    @Test("rumore e pagina vuota: nessuna rotazione")
    func nessunaInclinazione() {
        var seed: UInt64 = 7
        let noise = (0..<350_000).map { _ -> UInt8 in
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return UInt8(truncatingIfNeeded: seed >> 40)
        }
        #expect(PageCleanup.skew(gray: noise, width: 500, height: 700, stride: 500) == 0)
        #expect(PageCleanup.analyze(gray: [UInt8](repeating: 230, count: 350_000), width: 500, height: 700).skew == 0)
    }

    @Test("stampa che tocca il bordo alto: segnalata; polvere e pagina normale no")
    func taglioInAlto() {
        var gray = text(tilted: 0)
        #expect(!PageCleanup.analyze(gray: gray, width: 500, height: 700).cutAtTop)
        for y in 0..<3 { gray[y * 500 + 200] = 20 }
        #expect(!PageCleanup.analyze(gray: gray, width: 500, height: 700).cutAtTop)
        for y in 0..<5 { for x in 30..<60 where x % 3 != 0 { gray[y * 500 + x] = 30 } }
        #expect(PageCleanup.analyze(gray: gray, width: 500, height: 700).cutAtTop)
    }

    @Test("foglio finale: A4 intero se mancano pochi millimetri, sopra dal vassoio e sotto dal vetro")
    func foglioFinale() {
        let feeder = PageCleanup.canvas(width: 1648, height: 2270, resolution: 200, fromFeeder: true)
        #expect(feeder == (1654, 2339, 69))
        #expect(PageCleanup.canvas(width: 2480, height: 3437, resolution: 300, fromFeeder: false) == (2480, 3508, 0))
        // Uno scontrino resta com'è.
        #expect(PageCleanup.canvas(width: 600, height: 1500, resolution: 200, fromFeeder: true) == (600, 1500, 0))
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
