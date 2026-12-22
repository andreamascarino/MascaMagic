import Foundation

/// Il microfono resta aperto anche mentre MascaMagic parla, quindi sente pure la sua voce dagli
/// altoparlanti. Questo filtro confronta le parole sentite con quelle che sta dicendo e tiene
/// solo quelle della persona, tollerando le parole storpiate dal riconoscimento.
public enum EchoFilter {
    public struct Result: Equatable, Sendable {
        /// Le parole della persona, come le ha scritte il riconoscimento.
        public var words: String
        /// Posizione della prima parola della persona tra quelle sentite.
        public var start: Int?
        /// Si può interrompere la voce subito: non è un rumore né una parola storpiata.
        public var isCertain: Bool
    }

    /// - Parameters:
    ///   - heard: tutto ciò che il microfono ha capito in questo ascolto.
    ///   - spoken: ciò che MascaMagic ha detto durante questo ascolto (vuoto se taceva).
    ///   - settled: da questa posizione in poi la voce taceva: le parole sono tutte della persona.
    public static func filter(_ heard: String, spoken: String, settled: Int? = nil) -> Result {
        let pezzi = parole(heard)
        let dette = parole(spoken).map(norma).filter { !$0.isEmpty }
        guard !pezzi.isEmpty else { return Result(words: "", start: nil, isCertain: false) }
        guard !dette.isEmpty else { return Result(words: heard, start: 0, isCertain: true) }

        let confine = min(max(settled ?? pezzi.count, 0), pezzi.count)
        let sentite = pezzi.map(norma)
        let eco = segnaEco(Array(sentite.prefix(confine)), dette)

        var tenute: [Int] = []
        var certo = false
        var i = 0
        while i < confine {
            if eco[i] { i += 1; continue }
            var fine = i
            while fine < confine, !eco[fine] { fine += 1 }
            let tratto = sentite[i..<fine]
            let nuove = tratto.filter { p in !p.isEmpty && !dette.contains { simili(p, $0) } }
            let forte = nuove.contains { forti.contains($0) || $0.hasPrefix("masc") }
            // Una o due parole strane in mezzo all'eco sono la sua voce capita male.
            let inMezzo = i > 0 && fine < confine
            if forte || (nuove.count >= 2 && !(inMezzo && tratto.count <= 2)) {
                tenute.append(contentsOf: i..<fine)
                if forte || tratto.count >= 3 { certo = true }
            }
            i = fine
        }
        if confine < pezzi.count {
            tenute.append(contentsOf: confine..<pezzi.count)
            certo = true
        }
        return Result(
            words: tenute.map { pezzi[$0] }.joined(separator: " "),
            start: tenute.first,
            isCertain: certo
        )
    }

    /// Quante parole contiene un testo, contate come fa `filter`.
    public static func wordCount(_ text: String) -> Int { parole(text).count }

    // MARK: Parti

    /// Parole con cui si interrompe o si comanda: ne basta una, se MascaMagic non la sta dicendo.
    private static let forti: Set<String> = [
        "aspetta", "stop", "basta", "fermati", "fermo", "ferma", "zitto", "silenzio", "taci", "no", "sì",
        "fatto", "grazie", "chiudi", "apri", "scrivi", "premi", "clicca", "cerca", "annulla", "torna",
    ].reduce(into: []) { $0.insert(norma($1)) }

    private static func parole(_ text: String) -> [String] {
        text.replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "'", with: "' ")
            .split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// Solo lettere e cifre minuscole, senza accenti. «Sì» resta distinto dal «si» di «si apre».
    private static func norma(_ parola: String) -> String {
        let pulita = String(parola.lowercased().filter { $0.isLetter || $0.isNumber })
        return pulita == "sì" ? pulita : pulita.folding(options: .diacriticInsensitive, locale: nil)
    }

    /// Segna le sequenze di almeno due parole dette di fila anche da MascaMagic.
    private static func segnaEco(_ sentite: [String], _ dette: [String]) -> [Bool] {
        var eco = sentite.map(\.isEmpty)
        for h in sentite.indices {
            for s in dette.indices {
                var i = h, j = s, uguali = 0
                while i < sentite.count, j < dette.count {
                    // Il nome può arrivare spezzato in due: «masca magic».
                    if i > h, sentite[i].hasPrefix("magic"), sentite[i - 1].hasPrefix("masc") { i += 1; continue }
                    guard simili(sentite[i], dette[j]) else { break }
                    i += 1; j += 1; uguali += 1
                }
                if uguali >= 2 { for k in h..<i { eco[k] = true } }
            }
        }
        return eco
    }

    /// Uguali a meno di un errore (due nelle parole lunghe).
    private static func simili(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        if a.hasPrefix("masc"), b.hasPrefix("masc") { return true }
        // I comandi vanno sentiti con precisione: «apri» non è «apre».
        if forti.contains(a) { return false }
        let corta = min(a.count, b.count)
        let ammessi = corta >= 7 ? 2 : corta >= 4 ? 1 : 0
        guard ammessi > 0, abs(a.count - b.count) <= ammessi else { return false }
        return distanza(Array(a), Array(b)) <= ammessi
    }

    private static func distanza(_ a: [Character], _ b: [Character]) -> Int {
        var riga = Array(0...b.count)
        for i in 1...a.count {
            var diagonale = riga[0]
            riga[0] = i
            for j in 1...b.count {
                let sopra = riga[j]
                riga[j] = min(sopra + 1, riga[j - 1] + 1, diagonale + (a[i - 1] == b[j - 1] ? 0 : 1))
                diagonale = sopra
            }
        }
        return riga[b.count]
    }
}
