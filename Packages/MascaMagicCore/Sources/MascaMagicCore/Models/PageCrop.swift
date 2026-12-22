import Foundation

/// Riquadro scelto dall'utente su una pagina, in frazioni della pagina (origine in alto a sinistra).
public struct PageCrop: Sendable, Hashable {
    public enum Corner: Sendable, Hashable, CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight

        public var isLeft: Bool { self == .topLeft || self == .bottomLeft }
        public var isTop: Bool { self == .topLeft || self == .topRight }
    }

    /// Lato minimo: sotto questa misura gli angoli si coprirebbero tra loro.
    public static let minSide = 0.08
    public static let full = PageCrop(left: 0, top: 0, right: 1, bottom: 1)

    public private(set) var left: Double
    public private(set) var top: Double
    public private(set) var right: Double
    public private(set) var bottom: Double

    public init(left: Double, top: Double, right: Double, bottom: Double) {
        self.left = left
        self.top = top
        self.right = right
        self.bottom = bottom
    }

    public var width: Double { right - left }
    public var height: Double { bottom - top }
    /// Vero se comprende in pratica tutta la pagina: non c'è niente da ritagliare.
    public var isFull: Bool { left < 0.004 && top < 0.004 && right > 0.996 && bottom > 0.996 }

    /// Porta un angolo in un punto, restando nella pagina e senza scavalcare l'angolo opposto.
    public func moving(_ corner: Corner, toX x: Double, y: Double) -> PageCrop {
        var copy = self
        if corner.isLeft {
            copy.left = min(max(x, 0), right - Self.minSide)
        } else {
            copy.right = max(min(x, 1), left + Self.minSide)
        }
        if corner.isTop {
            copy.top = min(max(y, 0), bottom - Self.minSide)
        } else {
            copy.bottom = max(min(y, 1), top + Self.minSide)
        }
        return copy
    }

    /// Sposta tutto il riquadro senza cambiarne la misura.
    public func shifted(x: Double, y: Double) -> PageCrop {
        let dx = min(max(x, -left), 1 - right), dy = min(max(y, -top), 1 - bottom)
        return PageCrop(left: left + dx, top: top + dy, right: right + dx, bottom: bottom + dy)
    }

    /// Lo stesso riquadro sulla pagina girata di `quarterTurns` quarti in senso orario (negativi: antiorario).
    public func turned(by quarterTurns: Int) -> PageCrop {
        (0..<(((quarterTurns % 4) + 4) % 4)).reduce(self) { crop, _ in
            PageCrop(left: 1 - crop.bottom, top: crop.left, right: 1 - crop.top, bottom: crop.right)
        }
    }
}
