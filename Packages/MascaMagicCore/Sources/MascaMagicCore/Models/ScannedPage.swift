import Foundation

/// Disposizione dei pixel di un'immagine non compressa.
public enum PixelLayout: String, Sendable, Hashable, Codable {
    /// 1 byte per pixel, 0 = nero, 255 = bianco.
    case gray8
    /// 3 byte per pixel, RGB.
    case rgb8

    public var bytesPerPixel: Int {
        switch self {
        case .gray8: 1
        case .rgb8: 3
        }
    }
}

/// Immagine non compressa, indipendente da framework Apple.
public struct RawImage: Sendable, Hashable {
    public let width: Int
    public let height: Int
    public let layout: PixelLayout
    public let bytesPerRow: Int
    public let pixels: Data

    /// Crea l'immagine controllando che i dati bastino. Lancia `ScanError.protocolViolation` altrimenti.
    public init(width: Int, height: Int, layout: PixelLayout, bytesPerRow: Int? = nil, pixels: Data) throws(ScanError) {
        let rowBytes = bytesPerRow ?? width * layout.bytesPerPixel
        guard width > 0, height > 0 else {
            throw .protocolViolation("Dimensioni immagine non valide: \(width)×\(height)")
        }
        guard rowBytes >= width * layout.bytesPerPixel else {
            throw .protocolViolation("bytesPerRow \(rowBytes) troppo piccolo per larghezza \(width)")
        }
        guard pixels.count >= rowBytes * height else {
            throw .protocolViolation("Dati immagine insufficienti: \(pixels.count) byte, attesi \(rowBytes * height)")
        }
        self.width = width
        self.height = height
        self.layout = layout
        self.bytesPerRow = rowBytes
        self.pixels = pixels
    }
}

/// Formato di un'immagine già codificata dallo scanner.
public enum EncodedImageType: String, Sendable, Hashable, Codable {
    case jpeg
    case png
    case tiff
}

/// Contenuto di una pagina scansionata.
public enum PageImage: Sendable, Hashable {
    case encoded(Data, EncodedImageType)
    case raw(RawImage)
}

/// Una pagina restituita da un motore.
public struct ScannedPage: Sendable, Hashable, Identifiable {
    public let id: UUID
    /// Posizione nella sequenza (0 = prima pagina).
    public let index: Int
    public let image: PageImage
    /// Risoluzione effettiva in DPI.
    public let resolution: Int
    /// Righe realmente valide quando l'immagine codificata dichiara un'altezza maggiore
    /// (Brother con ADF: il JPEG dichiara 11000 righe, quelle vere sono il contatore `lines`).
    /// `nil` = usa l'altezza dell'immagine.
    public let validLineCount: Int?
    /// Quarti di giro in senso orario chiesti dall'utente; si applicano all'anteprima e al file.
    public var quarterTurns: Int
    /// Vero se il foglio è passato dall'alimentatore, che di solito non legge i primi millimetri.
    public var fromFeeder: Bool
    /// Riquadro da tenere scelto dall'utente, sulla pagina raddrizzata e non ancora girata; `nil` = tutta.
    public var crop: PageCrop?
    /// Gradi in senso orario aggiunti a mano, oltre al raddrizzamento automatico.
    public var manualTilt: Double = 0
    /// Formato chiesto allo scanner: se mancano pochi millimetri si riporta il foglio a questa misura.
    public var paperSize: PaperSize = .a4
    /// Correzioni automatiche da applicare.
    public var corrections: PageCorrections = .all

    public static let maxManualTilt = 30.0

    /// Tiene i gradi nei limiti e aggancia lo zero, così è facile tornare com'era.
    public static func limitedTilt(_ degrees: Double) -> Double {
        abs(degrees) < 0.1 ? 0 : min(max(degrees, -maxManualTilt), maxManualTilt)
    }

    /// Vero se le due versioni della pagina si vedono uguali (stesso giro, stesso ritaglio).
    public func looksLike(_ other: ScannedPage) -> Bool {
        id == other.id && quarterTurns == other.quarterTurns && crop == other.crop
            && manualTilt == other.manualTilt && corrections == other.corrections
    }

    public init(
        id: UUID = UUID(), index: Int, image: PageImage, resolution: Int, validLineCount: Int? = nil,
        quarterTurns: Int = 0, fromFeeder: Bool = false, crop: PageCrop? = nil
    ) {
        self.id = id
        self.index = index
        self.image = image
        self.resolution = resolution
        self.validLineCount = validLineCount
        self.quarterTurns = quarterTurns
        self.fromFeeder = fromFeeder
        self.crop = crop
    }
}

/// Una riga di testo riconosciuta in una pagina, con la posizione in frazioni della pagina
/// (origine in basso a sinistra, come in Vision e nei PDF).
public struct RecognizedLine: Sendable, Hashable {
    public var text: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(text: String, x: Double, y: Double, width: Double, height: Double) {
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Eventi emessi durante una scansione.
public enum ScanEvent: Sendable, Hashable {
    /// Avanzamento: frazione tra 0 e 1 se nota, più un messaggio per l'utente.
    case progress(fraction: Double?, message: String)
    case page(ScannedPage)
    case finished(pageCount: Int)
}
