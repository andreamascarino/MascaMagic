import Foundation

/// Ricompone il testo estratto da un PDF: le righe spezzate dall'impaginazione tornano paragrafi,
/// così in Word il testo si modifica senza un «a capo» a ogni riga.
public enum TextReflow {
    /// Una riga è «piena» (cioè andata a capo per mancanza di spazio) se è lunga almeno
    /// questa frazione della riga più lunga della pagina.
    static let fullLineRatio = 0.7
    /// Sotto questa lunghezza della riga più lunga la pagina non contiene testo andato a capo.
    static let minimumWrappedLength = 40

    public static func paragraphs(from pageText: String) -> String {
        let lines = pageText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let longest = lines.map(\.count).max() ?? 0
        guard longest > 0 else { return "" }
        // Righe tutte corte (elenchi, intestazioni, tabelle): ognuna resta un paragrafo a sé.
        guard longest >= minimumWrappedLength else {
            return lines.filter { !$0.isEmpty }.joined(separator: "\n")
        }
        let threshold = Int((Double(longest) * fullLineRatio).rounded(.up))

        var paragraphs: [String] = []
        var current = ""
        func close() {
            if !current.isEmpty { paragraphs.append(current) }
            current = ""
        }
        for line in lines {
            if line.isEmpty {
                close()
                continue
            }
            if current.isEmpty {
                current = line
            } else if current.hasSuffix("-"), let first = line.first, first.isLowercase {
                // Parola spezzata dal trattino a fine riga.
                current.removeLast()
                current += line
            } else {
                current += " " + line
            }
            // Una riga corta chiude il paragrafo; una piena continua nella successiva.
            if line.count < threshold { close() }
        }
        close()
        return paragraphs.joined(separator: "\n")
    }
}
