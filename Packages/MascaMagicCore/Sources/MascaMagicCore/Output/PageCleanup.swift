import Foundation

/// Correzione automatica di una pagina: strisce nere da togliere ai bordi, livelli di bianco e nero e inclinazione.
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
    /// Inclinazione del contenuto in gradi, positiva in senso orario; 0 se il foglio è dritto o non si capisce.
    public var skew: Double
    /// Spostamento della pagina raddrizzata, in frazioni di larghezza e altezza (verso destra e verso il basso):
    /// serve quando, girando un foglio molto storto, un pezzo di contenuto uscirebbe dal bordo.
    public var shiftX: Double = 0
    public var shiftY: Double = 0
    /// Vero se qualcosa di stampato tocca il bordo alto: probabilmente ne manca un pezzo.
    public var cutAtTop: Bool

    public init(
        left: Double = 0, right: Double = 0, top: Double = 0, bottom: Double = 0, black: Int = 0, white: Int = 255,
        skew: Double = 0, cutAtTop: Bool = false
    ) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
        self.black = black
        self.white = white
        self.skew = skew
        self.cutAtTop = cutAtTop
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
    /// `tilt`: gradi in senso orario che l'utente aggiunge a mano; si tolgono dall'inclinazione da correggere.
    /// `corrections`: quali correzioni sono accese.
    public static func analyze(
        gray: [UInt8], width: Int, height: Int, bytesPerRow: Int? = nil, tilt: Double = 0, corrections: PageCorrections = .all
    ) -> PageCorrection {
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
            guard corrections.cleansEdges else { return 0 }
            let limit = max(1, Int(Double(count) * maxEdge))
            var found = 0
            while found <= limit, isDark(found) { found += 1 }
            guard found > 0, found <= limit else { return 0 }
            // Un pixel in più: il passaggio tra ombra e carta è sfumato.
            return found + 1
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
        var correction = PageCorrection(
            left: Double(left) / Double(width),
            right: Double(right) / Double(width),
            top: Double(top) / Double(height),
            bottom: Double(bottom) / Double(height),
            black: corrections.brightens ? black : 0,
            white: corrections.brightens ? white : 255,
            // Senza carta riconoscibile è una fotografia: le sue linee non dicono se il foglio è storto.
            skew: white == 255 || !corrections.straightens ? 0 : skew(gray: gray, width: width, height: height, stride: stride),
            cutAtTop: top == 0 && touchesTop(gray: gray, width: width, stride: stride, white: white)
        )
        correction.skew -= tilt
        if correction.skew != 0 {
            (correction.shiftX, correction.shiftY) = shift(
                gray: gray, columns: left..<(width - right), rows: top..<(height - bottom), stride: stride,
                skew: correction.skew, inkBelow: white - 90
            )
        }
        return correction
    }

    /// Minimo spostamento che riporta nel foglio tutto l'inchiostro dopo il raddrizzamento.
    private static func shift(
        gray: [UInt8], columns: Range<Int>, rows: Range<Int>, stride: Int, skew: Double, inkBelow limit: Int
    ) -> (x: Double, y: Double) {
        let width = Double(columns.count), height = Double(rows.count)
        let cosine = cos(skew * .pi / 180), sine = sin(skew * .pi / 180)
        let reach = Int((width + height) / 2) + 2
        var xs = [Int](repeating: 0, count: reach * 2 + 1), ys = xs
        for y in rows {
            for x in columns where Int(gray[y * stride + x]) < limit {
                let dx = Double(x - columns.lowerBound) - width / 2, dy = Double(y - rows.lowerBound) - height / 2
                xs[Int((dx * cosine + dy * sine).rounded()) + reach] += 1
                ys[Int((dy * cosine - dx * sine).rounded()) + reach] += 1
            }
        }
        func needed(_ counts: [Int], side: Double) -> Double {
            // Meno di tre punti sulla stessa riga: polvere.
            guard let first = counts.firstIndex(where: { $0 >= 3 }), let last = counts.lastIndex(where: { $0 >= 3 }) else { return 0 }
            let low = Double(first - reach), high = Double(last - reach), limit = side / 2 - side * 0.015
            if high - low > limit * 2 { return -(low + high) / 2 / side }
            if low < -limit { return (-limit - low) / side }
            if high > limit { return (limit - high) / side }
            return 0
        }
        return (needed(xs, side: width), needed(ys, side: height))
    }

    /// Inchiostro sulla prima riga: più di qualche granello di polvere, meno di un'immagine a tutta pagina.
    private static func touchesTop(gray: [UInt8], width: Int, stride: Int, white: Int) -> Bool {
        let limit = max(white - 90, 0)
        return (0..<2).allSatisfy { y in
            var ink = 0
            for x in 0..<width where Int(gray[y * stride + x]) < limit { ink += 1 }
            return (0.012...0.4).contains(Double(ink) / Double(width))
        }
    }

    static let maxSkew = 15.0

    /// Inclinazione in gradi, dalle righe di testo e dai bordi stampati: all'angolo giusto i contorni
    /// orizzontali cadono tutti sulle stesse righe. Se la pagina non ne ha abbastanza si guardano
    /// quelli verticali (fogli messi di traverso); se non è chiaro nemmeno così, 0.
    static func skew(gray: [UInt8], width: Int, height: Int, stride: Int) -> Double {
        // I margini si saltano: ombre e bordi del foglio non dicono com'è girato il contenuto.
        let xs = (width * 3 / 100 + 1)..<(width - width * 3 / 100 - 1)
        let ys = (height * 3 / 100 + 1)..<(height - height * 3 / 100 - 1)
        guard xs.count > 10, ys.count > 10 else { return 0 }
        var horizontal: [(along: Double, across: Double)] = []
        var vertical: [(along: Double, across: Double)] = []
        for y in ys {
            for x in xs {
                let value = Int(gray[y * stride + x])
                if abs(value - Int(gray[(y - 1) * stride + x])) > 60 { horizontal.append((Double(x), Double(y))) }
                if abs(value - Int(gray[y * stride + x - 1])) > 60 { vertical.append((Double(y), Double(x))) }
            }
        }
        if let angle = alignment(of: horizontal, length: width, size: height) { return angle }
        // Per i contorni verticali la stessa rotazione ha segno opposto.
        if let angle = alignment(of: vertical, length: height, size: width) { return -angle }
        return 0
    }

    private static func alignment(of edges: [(along: Double, across: Double)], length: Int, size: Int) -> Double? {
        guard edges.count >= 200 else { return nil }
        let margin = Int(Double(length) * 0.28) + 2
        func score(_ degrees: Double) -> Double {
            let slope = tan(degrees * .pi / 180)
            var rows = [Int](repeating: 0, count: size + margin * 2)
            for edge in edges {
                let row = Int((edge.across - edge.along * slope).rounded()) + margin
                if rows.indices.contains(row) { rows[row] += 1 }
            }
            return rows.reduce(0) { $0 + Double($1 * $1) }
        }
        let coarse = Swift.stride(from: -maxSkew, through: maxSkew, by: 0.5).map { (angle: $0, score: score($0)) }
        guard let start = coarse.max(by: { $0.score < $1.score }) else { return nil }
        let fine = (-5...5).map { step -> (angle: Double, score: Double) in
            let angle = start.angle + Double(step) / 10
            return (angle, score(angle))
        }
        guard let best = fine.max(by: { $0.score < $1.score }) else { return nil }
        // Contorni senza una direzione (fotografie, disegni, rumore): il punteggio cambia poco con l'angolo.
        let typical = coarse.map(\.score).sorted()[coarse.count / 2]
        guard best.score >= typical * (abs(best.angle) > 5 ? 2.5 : 1.5), abs(best.angle) < maxSkew else { return nil }
        return abs(best.angle) < 0.15 ? 0 : best.angle
    }

    /// Foglio su cui rimettere la pagina, in pixel, e quanto spazio bianco lasciare sopra.
    /// Se manca solo qualche millimetro al formato chiesto (margini che lo scanner non legge) si torna al foglio intero:
    /// dal vassoio manca l'inizio del foglio, dal vetro la fine.
    static func canvas(width: Int, height: Int, resolution: Double, fromFeeder: Bool, paper: PaperSize = .a4) -> (width: Int, height: Int, top: Int) {
        let mm = paper.millimeters
        let fullWidth = Int((mm.width / 25.4 * resolution).rounded()), fullHeight = Int((mm.height / 25.4 * resolution).rounded())
        guard resolution > 0, height < fullHeight, Double(height) >= Double(fullHeight) * 0.93,
              width <= fullWidth, Double(width) >= Double(fullWidth) * 0.95 else { return (width, height, 0) }
        return (fullWidth, fullHeight, fromFeeder ? fullHeight - height : 0)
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
    static let analysisSize = 1000

    /// Pagina ripulita, raddrizzata e riportata su un A4 intero; se qualcosa non riesce torna l'immagine di partenza.
    /// `cutAtTop` dice se in alto sembra mancare un pezzo di stampa: quello non si può ricostruire.
    /// `paper` è il formato a cui riportare il foglio; `nil` = lasciarlo com'è.
    /// `correction` si calcola sempre sulla pagina a piena risoluzione, così anteprima e file coincidono.
    static func cleaned(
        _ image: CGImage, correction: PageCorrection, resolution: Double, fromFeeder: Bool, paper: PaperSize?
    ) -> (image: CGImage, cutAtTop: Bool) {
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
        if correction.changesLevels { result = applyLevels(correction.levelTable, to: result) ?? result }
        result = placed(result, correction: correction, resolution: resolution, fromFeeder: fromFeeder, paper: paper) ?? result
        return (result, correction.cutAtTop)
    }

    /// Mette la pagina sul foglio bianco finale girandola di `skew` gradi al contrario.
    private static func placed(
        _ image: CGImage, correction: PageCorrection, resolution: Double, fromFeeder: Bool, paper: PaperSize?
    ) -> CGImage? {
        let skew = correction.skew
        let sheet = paper.map {
            canvas(width: image.width, height: image.height, resolution: resolution, fromFeeder: fromFeeder, paper: $0)
        } ?? (width: image.width, height: image.height, top: 0)
        guard skew != 0 || sheet.width != image.width || sheet.height != image.height else { return image }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: sheet.width, height: sheet.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: sheet.width, height: sheet.height))
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let left = CGFloat((sheet.width - image.width) / 2)
        let bottom = CGFloat(sheet.height - image.height - sheet.top)
        context.interpolationQuality = skew == 0 ? .none : .high
        context.translateBy(
            x: left + width * (0.5 + CGFloat(correction.shiftX)), y: bottom + height * (0.5 - CGFloat(correction.shiftY))
        )
        // In Core Graphics un angolo positivo gira in senso antiorario: raddrizza ciò che pende in senso orario.
        context.rotate(by: skew * .pi / 180)
        context.draw(image, in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height))
        return context.makeImage()
    }

    /// Riduce l'immagine se supera `maxDimension` nel lato lungo; `nil` se non serve o se non riesce.
    static func downscaled(_ image: CGImage, to maxDimension: Int) -> CGImage? {
        let longest = max(image.width, image.height)
        guard longest > maxDimension else { return nil }
        let scale = Double(maxDimension) / Double(longest)
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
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
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func analyze(_ image: CGImage, tilt: Double = 0, corrections: PageCorrections = .all) -> PageCorrection {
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
        return analyze(gray: pixels, width: width, height: height, bytesPerRow: context.bytesPerRow, tilt: tilt, corrections: corrections)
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

    /// Ritaglia il riquadro scelto dall'utente.
    static func cropped(_ image: CGImage, to crop: PageCrop) -> CGImage? {
        let width = Double(image.width), height = Double(image.height)
        return image.cropping(to: CGRect(
            x: (crop.left * width).rounded(), y: (crop.top * height).rounded(),
            width: max((crop.width * width).rounded(), 1), height: max((crop.height * height).rounded(), 1)
        ))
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
