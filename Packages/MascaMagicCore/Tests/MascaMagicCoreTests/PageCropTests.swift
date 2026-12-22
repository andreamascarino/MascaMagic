import Testing
@testable import MascaMagicCore

@Suite("Ritaglio scelto con il mouse")
struct PageCropTests {
    private let crop = PageCrop(left: 0.25, top: 0.125, right: 0.75, bottom: 0.5)

    @Test("un angolo si sposta da solo, resta nella pagina e non scavalca quello opposto")
    func angoli() {
        let moved = crop.moving(.topLeft, toX: 0.5, y: -3)
        #expect(moved == PageCrop(left: 0.5, top: 0, right: 0.75, bottom: 0.5))
        let limit = crop.moving(.bottomRight, toX: 0, y: 0)
        #expect(limit.left == crop.left && limit.top == crop.top)
        #expect(abs(limit.width - PageCrop.minSide) < 1e-9 && abs(limit.height - PageCrop.minSide) < 1e-9)
    }

    @Test("spostando tutto il riquadro la misura non cambia")
    func spostamento() {
        #expect(crop.shifted(x: 9, y: -9) == PageCrop(left: 0.5, top: 0, right: 1, bottom: 0.375))
    }

    @Test("pagina girata: il riquadro la segue e torna uguale")
    func giro() {
        #expect(crop.turned(by: 1) == PageCrop(left: 0.5, top: 0.25, right: 0.875, bottom: 0.75))
        for turns in 0..<4 { #expect(crop.turned(by: turns).turned(by: -turns) == crop) }
        #expect(PageCrop.full.turned(by: 3).isFull)
        #expect(!crop.isFull)
    }
}
