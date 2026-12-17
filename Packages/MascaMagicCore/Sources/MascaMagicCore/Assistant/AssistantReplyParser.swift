import Foundation

public enum AssistantReplyParser {
    private static let etichettaPredefinita = "Sì, aprilo tu"

    /// Tollerante: non lancia mai. Se il JSON non si trova, il testo diventa la frase.
    public static func parse(_ text: String) -> AssistantReply {
        let pulito = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let ripiego = AssistantReply(mood: .contento, say: pulito, steps: [])

        guard let inizio = pulito.firstIndex(of: "{"),
              let fine = pulito.lastIndex(of: "}"),
              inizio < fine,
              let dati = String(pulito[inizio...fine]).data(using: .utf8),
              let json = try? JSONDecoder().decode(JSONValue.self, from: dati),
              case .object = json
        else { return ripiego }

        let umore = json["umore"]?.stringValue.flatMap { HatMood(rawValue: $0.lowercased()) }
            .flatMap { HatMood.perIlModello.contains($0) ? $0 : nil } ?? .contento
        let frase = json["frase"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        var passi: [AssistantStep] = []
        for voce in json["passi"]?.arrayValue ?? [] {
            guard let testo = voce["testo"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !testo.isEmpty else { continue }
            let dettaglio = voce["dettaglio"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            let azione = voce["azione"].flatMap(leggiAzione)
            var etichetta: String?
            if azione != nil {
                let e = voce["azione"]?["etichetta"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                etichetta = (e?.isEmpty == false) ? e : etichettaPredefinita
            }
            passi.append(AssistantStep(
                id: passi.count + 1,
                text: testo,
                detail: (dettaglio?.isEmpty == false) ? dettaglio : nil,
                action: azione,
                actionLabel: etichetta
            ))
        }

        let finito = json["fine"] == .bool(true)
        // Una risposta vuota ma ben formata (c'è "frase") è voluta: in modalità a voce vuol dire «non era per me».
        if frase.isEmpty && passi.isEmpty && !finito && json["frase"] == nil { return ripiego }
        return AssistantReply(mood: umore, say: frase, steps: passi, done: finito, continues: json["continua"] == .bool(true))
    }

    private static func leggiAzione(_ v: JSONValue) -> AssistantAction? {
        func campo(_ nome: String) -> String {
            v[nome]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        switch v["tipo"]?.stringValue?.lowercased() {
        case "posta":
            return .newMail(to: campo("a"), subject: campo("oggetto"), body: v["testo"]?.stringValue ?? "")
        case "scrivi":
            // Il testo si batte così com'è: spazi e a capo compresi.
            guard let testo = v["valore"]?.stringValue, !testo.isEmpty else { return nil }
            return .typeText(testo, inMainText: campo("dove").lowercased() == "testo")
        case "clic":
            func millesimi(_ nome: String) -> Double? {
                guard case .number(let n)? = v[nome], (0...1000).contains(n) else { return nil }
                return n
            }
            let x = millesimi("x"), y = millesimi("y")
            let nome = campo("nome")
            // Serve almeno il nome, oppure il punto completo.
            guard !nome.isEmpty || (x != nil && y != nil) else { return nil }
            let punto = (x != nil && y != nil)
            return .click(name: nome, x: punto ? x : nil, y: punto ? y : nil, double: v["doppio"] == .bool(true))
        case "tasto":
            return AssistantKey(rawValue: campo("valore").lowercased().replacingOccurrences(of: " ", with: ""))
                .map { .pressKey($0) }
        default:
            break
        }
        guard let tipo = v["tipo"]?.stringValue,
              let valore = v["valore"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !valore.isEmpty else { return nil }
        switch tipo.lowercased() {
        case "impostazioni":
            return AssistantSettingsPanes.urls[valore] != nil ? .openSettings(pane: valore) : nil
        case "app":
            return .openApp(name: valore)
        case "cartella":
            return AssistantFolder(rawValue: valore.lowercased()).map { .openFolder($0) }
        case "pagina":
            guard let url = URL(string: valore), url.scheme?.lowercased() == "https",
                  let host = url.host, !host.isEmpty else { return nil }
            return .openWebPage(url)
        case "mascamagic":
            return AssistantFeature(rawValue: valore.lowercased()).map { .openFeature($0) }
        default:
            return nil
        }
    }
}
