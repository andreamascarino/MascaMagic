import Foundation

/// Correzioni automatiche della pagina; di norma tutte accese.
public struct PageCorrections: Sendable, Codable, Hashable {
    public var straightens: Bool
    /// Toglie le ombre ai bordi e riporta il foglio alla misura intera.
    public var cleansEdges: Bool
    public var brightens: Bool

    public init(straightens: Bool = true, cleansEdges: Bool = true, brightens: Bool = true) {
        self.straightens = straightens
        self.cleansEdges = cleansEdges
        self.brightens = brightens
    }

    public static let all = PageCorrections()
}

public enum FileQuality: String, Sendable, Codable, CaseIterable, Hashable {
    case light
    case normal
    case sharp

    public var displayName: String {
        switch self {
        case .light: "Leggero"
        case .normal: "Normale"
        case .sharp: "Nitido"
        }
    }

    public var jpegQuality: Double {
        switch self {
        case .light: 0.6
        case .normal: 0.85
        case .sharp: 0.95
        }
    }
}

/// «Opzioni avanzate» della scansione: di norma non si toccano e vale `normal`, cioè le scelte automatiche.
public struct AdvancedOptions: Sendable, Codable, Hashable {
    /// DPI scelti a mano; `nil` = automatica (vedi `ScanSettings.automatic`).
    public var resolution: Int?
    public var paperSize: PaperSize
    /// «Bianco e nero» senza toni di grigio.
    public var pureBlack: Bool
    public var quality: FileQuality
    public var corrections: PageCorrections

    public init(
        resolution: Int? = nil, paperSize: PaperSize = .a4, pureBlack: Bool = false,
        quality: FileQuality = .normal, corrections: PageCorrections = .all
    ) {
        self.resolution = resolution
        self.paperSize = paperSize
        self.pureBlack = pureBlack
        self.quality = quality
        self.corrections = corrections
    }

    public static let normal = AdvancedOptions()

    /// Risoluzioni proposte, se lo scanner le dichiara.
    public static func resolutions(for capabilities: ScannerCapabilities?) -> [Int] {
        [150, 300, 600].filter { capabilities?.resolutions.contains($0) ?? true }
    }

    /// Formati proposti: dal vetro solo quelli che ci stanno; dal vassoio lo scanner non dichiara limiti.
    public static func paperSizes(for capabilities: ScannerCapabilities?, source: ScanSource) -> [PaperSize] {
        guard source == .flatbed, let sizes = capabilities?.flatbedPaperSizes, !sizes.isEmpty else { return PaperSize.allCases }
        return PaperSize.allCases.filter(sizes.contains)
    }

    /// Scelte valide per lo scanner in uso: ciò che non sa fare torna automatico. L'originale non cambia,
    /// così tornando allo scanner di prima si ritrova la scelta fatta.
    public func adapted(to capabilities: ScannerCapabilities?, source: ScanSource) -> AdvancedOptions {
        var copy = self
        if let resolution, !Self.resolutions(for: capabilities).contains(resolution) { copy.resolution = nil }
        let sizes = Self.paperSizes(for: capabilities, source: source)
        if !sizes.contains(paperSize) { copy.paperSize = sizes.contains(.a4) ? .a4 : sizes.first ?? .a4 }
        return copy
    }
}

extension ScanSettings {
    /// Le impostazioni automatiche con sopra le «Opzioni avanzate».
    public func applying(_ options: AdvancedOptions) -> ScanSettings {
        var result = automatic
        if let resolution = options.resolution { result.resolution = resolution }
        result.paperSize = options.paperSize
        result.jpegQuality = options.quality.jpegQuality
        if result.colorMode != .color, options.pureBlack { result.colorMode = .blackAndWhite }
        return result
    }
}
