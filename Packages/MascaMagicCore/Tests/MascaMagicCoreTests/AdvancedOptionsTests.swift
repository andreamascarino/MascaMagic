import Foundation
import Testing
@testable import MascaMagicCore

@Suite("Opzioni avanzate")
struct AdvancedOptionsTests {
    @Test("valori normali: identiche alle impostazioni automatiche")
    func normali() {
        for source in ScanSource.allCases {
            for mode in ColorMode.allCases {
                let settings = ScanSettings(source: source, colorMode: mode)
                #expect(settings.applying(.normal) == settings.automatic)
            }
        }
    }

    @Test("le scelte a mano arrivano alle impostazioni; il nero puro vale solo in bianco e nero")
    func aMano() {
        let options = AdvancedOptions(resolution: 600, paperSize: .a5, pureBlack: true, quality: .light)
        let gray = ScanSettings(source: .feeder, colorMode: .grayscale).applying(options)
        #expect(gray.resolution == 600 && gray.paperSize == .a5 && gray.jpegQuality == 0.6 && gray.colorMode == .blackAndWhite)
        #expect(ScanSettings(colorMode: .color).applying(options).colorMode == .color)
    }

    @Test("si propone solo ciò che lo scanner dichiara, il resto torna automatico")
    func scanner() {
        let caps = ScannerCapabilities(sources: [.flatbed, .feeder], resolutions: [100, 300], flatbedPaperSizes: [.letter, .a4])
        #expect(AdvancedOptions.resolutions(for: caps) == [300])
        #expect(AdvancedOptions.resolutions(for: nil) == [150, 300, 600])
        #expect(AdvancedOptions.paperSizes(for: caps, source: .flatbed) == [.a4, .letter])
        #expect(AdvancedOptions.paperSizes(for: caps, source: .feeder) == PaperSize.allCases)
        let options = AdvancedOptions(resolution: 600, paperSize: .legal)
        #expect(options.adapted(to: caps, source: .flatbed) == .normal)
        #expect(options.adapted(to: caps, source: .feeder).paperSize == .legal)
    }

    @Test("si ricordano, e se illeggibili tornano normali")
    func memoria() throws {
        let name = "it.mascamagic.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = ScanPreferences(defaults: defaults)
        #expect(preferences.loadAdvancedOptions() == .normal)
        let options = AdvancedOptions(resolution: 150, pureBlack: true, corrections: PageCorrections(straightens: false))
        preferences.saveAdvancedOptions(options)
        #expect(preferences.loadAdvancedOptions() == options)
        defaults.set(Data("no".utf8), forKey: ScanPreferences.advancedKey)
        #expect(preferences.loadAdvancedOptions() == .normal)
    }

    @Test("un foglio Letter torna Letter, non A4")
    func foglio() {
        let sheet = PageCleanup.canvas(width: 1646, height: 2160, resolution: 200, fromFeeder: false, paper: .letter)
        #expect(sheet == (1700, 2200, 0))
    }
}
