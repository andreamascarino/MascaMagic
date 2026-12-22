import CoreGraphics
import MascaMagicCore

/// Anteprime per lo schermo: pagina decodificata (già ritagliata alle righe valide), ridotta, ripulita, girata
/// e convertita nel modo colore scelto. Il file salvato invece usa la pagina a piena risoluzione.
enum PreviewRenderer {
    /// Lato lungo massimo dell'anteprima in pixel: basta per uno schermo Retina e tiene bassa la memoria.
    static let maxDimension = 2000

    /// L'immagine e, insieme, il segnale che in alto sembra mancare un pezzo di stampa.
    static func render(_ page: ScannedPage, mode: ColorMode) throws(ScanError) -> (image: CGImage, cutAtTop: Bool) {
        try PageExporter.finishedPage(from: page, mode: mode, maxDimension: maxDimension)
    }
}
