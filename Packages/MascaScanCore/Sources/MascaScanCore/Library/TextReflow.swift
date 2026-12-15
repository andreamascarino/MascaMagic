import Foundation

/// Ricompone il testo estratto da un PDF: le righe spezzate dall'impaginazione tornano paragrafi,
/// così in Word il testo si modifica senza un «a capo» a ogni riga.
public enum TextReflow {
    /// Una riga è «piena» (cioè andata a capo per mancanza di spazio) se è lunga almeno
    /// questa frazione della riga più lunga della pagina.
    static let fullLineRatio = 0.7
    /// Sotto questa lunghezza della riga più lunga la pagina non contiene testo andato a capo.
    static let minimumWrappedLength = 40

    /// Cosa fare di una riga quando si ricompone il testo.
    public enum LineJoin: Sendable, Equatable {
        /// Riga vuota: si salta.
        case skip
        /// Comincia un paragrafo nuovo.
        case start
        /// Continua il paragrafo precedente, dopo uno spazio.
        case joinWithSpace
        /// Continua il paragrafo precedente ricomponendo la parola spezzata dal trattino.
        case joinDroppingHyphen
    }

    /// Decide riga per riga come ricomporre i paragrafi. Serve anche a chi deve conservare
    /// la formattazione, che applica le stesse decisioni al testo con gli attributi.
    public static func plan(for rawLines: [String]) -> [LineJoin] {
        let lines = rawLines.map { $0.trimmingCharacters(in: .whitespaces) }
        let longest = lines.map(\.count).max() ?? 0
        // Righe tutte corte (elenchi, intestazioni, tabelle): ognuna resta un paragrafo a sé.
        let wraps = longest >= minimumWrappedLength
        let threshold = Int((Double(longest) * fullLineRatio).rounded(.up))
        var plan: [LineJoin] = []
        var isOpen = false
        var previous = ""
        for line in lines {
            if line.isEmpty {
                plan.append(.skip)
                isOpen = false
                continue
            }
            if !isOpen {
                plan.append(.start)
            } else if previous.hasSuffix("-"), let first = line.first, first.isLowercase {
                plan.append(.joinDroppingHyphen)
            } else {
                plan.append(.joinWithSpace)
            }
            // Una riga corta chiude il paragrafo; una piena continua nella successiva.
            isOpen = wraps && line.count >= threshold
            previous = line
        }
        return plan
    }

    public static func paragraphs(from pageText: String) -> String {
        let lines = pageText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        var paragraphs: [String] = []
        for (line, join) in zip(lines, plan(for: lines)) {
            switch join {
            case .skip:
                continue
            case .start:
                paragraphs.append(line)
            case .joinWithSpace:
                paragraphs[paragraphs.count - 1] += " " + line
            case .joinDroppingHyphen:
                paragraphs[paragraphs.count - 1].removeLast()
                paragraphs[paragraphs.count - 1] += line
            }
        }
        return paragraphs.joined(separator: "\n")
    }
}
