import Foundation

/// Correzione automatica di una pagina: strisce nere da togliere ai bordi e livelli di bianco e nero.
/// La logica lavora su una copia ridotta in grigio, così si prova anche senza framework Apple.
public struct PageCorrection: Sendable, Hashable {
    /// Parte da togliere a ogni lato, come frazione della larghezza o dell'altezza (0 = niente).
    public var left: Double
    public var right: Double
    public var top: Double
    public var bottom: Double
    /// Valori di grigio che diventano nero pieno e bianco pieno.
    public var black: Int
    public var white: Int

    public init(left: Double = 0, right: Double = 0, top: Double = 0, bottom: Double = 0, black: Int = 0, white: Int = 255) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
        self.black = black
        self.white = white
    }

    public static let none = PageCorrection()

    public var cropsEdges: Bool { left > 0 || right > 0 || top > 0 || bottom > 0 }
    public var changesLevels: Bool { black > 0 || white < 255 }

    /// Tabella dei 256 valori corretti.
    public var levelTable: [UInt8] {
        let span = Double(max(white - black, 1))
        return (0...255).map { UInt8(min(max((Double($0 - black) / span * 255).rounded(), 0), 255)) }
    }
}

public enum PageCleanup {
    /// Una striscia più larga di così è contenuto della pagina, non un'ombra: non si tocca.
    static let maxEdge = 0.06
    static let darkValue: UInt8 = 60
    static let darkShare = 0.9

    /// Analizza una copia in grigio (0 = nero, 255 = bianco), righe dall'alto in basso.
    ///
    /// Prudente per scelta: i livelli si toccano solo se si riconosce la carta (un tono chiaro che copre
    /// almeno un terzo della pagina), così le fotografie restano come sono.
    public static func analyze(gray: [UInt8], width: Int, height: Int, bytesPerRow: Int? = nil) -> PageCorrection {
        let stride = bytesPerRow ?? width
        guard width >= 20, height >= 20, stride >= width, gray.count >= stride * (height - 1) + width else { return .none }

        func isDarkRow(_ y: Int) -> Bool {
            var dark = 0
            for x in 0..<width where gray[y * stride + x] < darkValue { dark += 1 }
            return Double(dark) >= Double(width) * darkShare
        }
        func isDarkColumn(_ x: Int) -> Bool {
            var dark = 0
            for y in 0..<height where gray[y * stride + x] < darkValue { dark += 1 }
            return Double(dark) >= Double(height) * darkShare
        }
        /// Pixel da togliere partendo da un lato; 0 se la striscia manca o è troppo larga.
        func edge(_ count: Int, _ isDark: (Int) -> Bool) -> Int {
            let limit = max(1, Int(Double(count) * maxEdge))
            var found = 0
            while found <= limit, isDark(found) { found += 1 }
            // Un pixel in più: il passaggio tra ombra e carta è sfumato.
            return found == 0 || found > limit ? 0 : found + 1
        }
        let top = edge(height) { isDarkRow($0) }
        let bottom = edge(height) { isDarkRow(height - 1 - $0) }
        let left = edge(width) { isDarkColumn($0) }
        let right = edge(width) { isDarkColumn(width - 1 - $0) }

        var histogram = [Int](repeating: 0, count: 256)
        for y in top..<(height - bottom) {
            for x in left..<(width - right) { histogram[Int(gray[y * stride + x])] += 1 }
        }
        let (black, white) = levels(histogram)
        return PageCorrection(
            left: Double(left) / Double(width),
            right: Double(right) / Double(width),
            top: Double(top) / Double(height),
            bottom: Double(bottom) / Double(height),
            black: black,
            white: white
        )
    }

    /// Punto di nero e di bianco; (0, 255) se non si riconosce la carta.
    static func levels(_ histogram: [Int]) -> (black: Int, white: Int) {
        let total = histogram.reduce(0, +)
        guard total > 0, let peak = (170...255).max(by: { histogram[$0] < histogram[$1] }) else { return (0, 255) }
        let paper = histogram[max(peak - 12, 0)...min(peak + 12, 255)].reduce(0, +)
        guard Double(paper) >= Double(total) / 3 else { return (0, 255) }
        // Poco sotto il tono della carta, così anche la sua grana diventa bianca.
        let white = min(peak - 6, 250)
        // L'inchiostro più scuro (0,5% dei pixel) diventa nero, senza esagerare.
        var seen = 0
        var black = 0
        for value in 0...70 {
            seen += histogram[value]
            black = value
            if Double(seen) >= Double(total) * 0.005 { break }
        }
        // Pagina senza inchiostro scuro: il nero resta dov'è, per non far comparire macchie.
        if Double(seen) < Double(total) * 0.005 { black = 0 }
        return (black, white)
    }
}

#if canImport(CoreGraphics)
import CoreGraphics

extension PageCleanup {
    /// Lato lungo della copia ridotta usata per l'analisi.
    static let analysisSize = 800

    /// Pagina ripulita; se qualcosa non riesce torna l'immagine di partenza.
    public static func cleaned(_ image: CGImage) -> CGImage {
        let correction = analyze(image)
        var result = image
        if correction.cropsEdges {
            let width = Double(image.width), height = Double(image.height)
            let rect = CGRect(
                x: (correction.left * width).rounded(),
                y: (correction.top * height).rounded(),
                width: (width * (1 - correction.left - correction.right)).rounded(.down),
                height: (height * (1 - correction.top - correction.bottom)).rounded(.down)
            )
            result = image.cropping(to: rect) ?? image
        }
        return correction.changesLevels ? (applyLevels(correction.levelTable, to: result) ?? result) : result
    }

    static func analyze(_ image: CGImage) -> PageCorrection {
        let scale = min(1, Double(analysisSize) / Double(max(image.width, image.height, 1)))
        let width = max(1, Int(Double(image.width) * scale)), height = max(1, Int(Double(image.height) * scale))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return .none }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let base = context.data else { return .none }
        let count = context.bytesPerRow * height
        let pixels = Array(UnsafeBufferPointer(start: base.bindMemory(to: UInt8.self, capacity: count), count: count))
        return analyze(gray: pixels, width: width, height: height, bytesPerRow: context.bytesPerRow)
    }

    private static func applyLevels(_ table: [UInt8], to image: CGImage) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let base = context.data else { return nil }
        let count = context.bytesPerRow * image.height
        let pixels = base.bindMemory(to: UInt8.self, capacity: count)
        table.withUnsafeBufferPointer { table in
            // Il quarto byte (trasparenza ignorata) può passare anche lui dalla tabella.
            for offset in 0..<count { pixels[offset] = table[Int(pixels[offset])] }
        }
        return context.makeImage()
    }

    /// Ruota in senso orario di `quarterTurns` quarti di giro.
    static func rotated(_ image: CGImage, quarterTurns: Int) -> CGImage? {
        let turns = ((quarterTurns % 4) + 4) % 4
        guard turns != 0 else { return image }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let swaps = turns % 2 == 1
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: swaps ? image.height : image.width, height: swaps ? image.width : image.height,
                  bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        let transform = switch turns {
        case 1: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: width)
        case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: width, ty: height)
        default: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: height, ty: 0)
        }
        context.interpolationQuality = .none
        context.concatenate(transform)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }
}
#endif
