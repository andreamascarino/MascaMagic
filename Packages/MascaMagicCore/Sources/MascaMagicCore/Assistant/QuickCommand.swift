import Foundation

/// Ordini a voce semplici, capiti dall'app senza chiedere al modello: partono subito.
/// Tutto ciò che non è riconosciuto con certezza torna `nil` e va al modello come sempre.
public enum QuickCommand {
    /// - Parameters:
    ///   - text: le parole capite dal microfono.
    ///   - apps: i nomi delle app installate (nomi dei file, senza `.app`).
    ///   - afterNewMail: l'ultima cosa fatta è stata aprire un nuovo messaggio di posta
    ///     (il testo va scritto nel corpo del messaggio).
    public static func parse(_ text: String, apps: [String], afterNewMail: Bool = false) -> AssistantReply? {
        let parole = pulisci(text)
        guard !parole.isEmpty, parole.count <= 12 else { return nil }
        let frase = parole.joined(separator: " ")

        if let risposta = scrivi(text, parole: parole, nelMessaggio: afterNewMail) { return risposta }
        if nuovoMessaggio.contains(frase) {
            return fatto("Ecco il nuovo messaggio.", .newMail(to: "", subject: "", body: ""))
        }
        if scansione.contains(frase) {
            return fatto("Ci penso io.", .openFeature(.scansione))
        }
        if let tasto = tasti[frase] ?? tasti[senza(prefissi: ["premi", "fai"], frase)] {
            return fatto("Fatto!", .pressKey(tasto))
        }
        if let tasto = sullaFinestra(parole) {
            return fatto("Fatto!", .pressKey(tasto))
        }
        if parole.first == "apri" || parole.first == "aprimi" || parole.first == "apre" {
            return apri(Array(parole.dropFirst()), apps: apps)
        }
        return nil
    }

    /// Parole con cui la persona chiude l'ascolto («ok chiudi», «grazie MascaMagic»), senza passare
    /// dal modello. Il nome può arrivare storpiato o spezzato dal riconoscimento («masca magic»).
    /// - Parameter waiting: MascaMagic ha appena chiesto di fare qualcosa: un semplice «ok grazie»
    ///   non basta a chiudere, serve un congedo esplicito.
    public static func isGoodbye(_ text: String, waiting: Bool = false) -> Bool {
        let (frase, conNome) = frase(text)
        if chiusure.contains(frase) { return true }
        return ringraziamenti.contains(frase) && (conNome || !waiting)
    }

    /// Un ringraziamento senza altro: non è una domanda e non dice che il passo è fatto.
    public static func isThanks(_ text: String) -> Bool {
        ringraziamenti.contains(frase(text).0)
    }

    /// «Ok fatto», «ci sono», «e adesso?»: la persona ha eseguito il passo e si va avanti.
    public static func isStepDone(_ text: String) -> Bool {
        var parole = frase(text).0.split(separator: " ").map(String.init)
        while let ultima = parole.last, ["grazie", "ok", "okay"].contains(ultima) { parole.removeLast() }
        if parole.isEmpty { return !isThanks(text) && soloAssenso(text) }
        return passoFatto.contains(parole.joined(separator: " "))
    }

    /// «Aspetta», «fermati», «no»: detto mentre MascaMagic parla o lavora, lo ferma senza
    /// chiudere l'ascolto. Con altre parole dietro («no, apri Safari») è un ordine nuovo.
    /// - Parameter working: sta eseguendo o ragionando. Se invece stava solo parlando, «no» e
    ///   «annulla» possono essere una risposta alla sua domanda e non valgono come «taci».
    public static func isStop(_ text: String, working: Bool = true) -> Bool {
        let detto = frase(text).0
        return taci.contains(detto) || (working && lasciaStare.contains(detto))
    }

    /// Il modello propone di chiudere (`fine`): gli si crede solo se la persona ha davvero salutato.
    public static func allowsClosing(_ text: String) -> Bool {
        guard !isStepDone(text) else { return false }
        return frase(text).0.split(separator: " ").contains { parola in
            ["grazie", "basta", "ciao", "arrivederci", "smetti"].contains(String(parola)) || parola.hasPrefix("chiud")
        }
    }

    /// Solo lettere minuscole, senza il nome e senza «ok» o «va bene» in testa; e se c'era il nome.
    private static func frase(_ text: String) -> (String, conNome: Bool) {
        let tutte = lettere(text)
        let parole = tutte.filter { !$0.hasPrefix("masc") && !$0.hasPrefix("magic") }
        let resto = parole.drop { ["ok", "okay", "va", "bene"].contains($0) }
        return (resto.joined(separator: " "), parole.count < tutte.count)
    }

    private static func lettere(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
    }

    /// Vero per «ok», «va bene» e basta (non per il solo nome o per il silenzio).
    private static func soloAssenso(_ text: String) -> Bool {
        lettere(text).contains { ["ok", "okay", "bene"].contains($0) }
    }

    private static let chiusure: Set<String> = [
        "chiudi", "chiudi grazie", "grazie chiudi", "chiuditi", "puoi chiudere", "grazie puoi chiudere",
        "basta", "basta così", "basta grazie", "basta così grazie",
        "smetti", "smetti di ascoltare", "non ascoltare più",
    ]

    private static let taci: Set<String> = [
        "aspetta", "aspetta un attimo", "aspetta aspetta", "un attimo", "fermati", "fermo", "ferma", "ferma tutto",
        "stop", "basta", "zitto", "stai zitto", "taci", "silenzio",
    ]

    private static let lasciaStare: Set<String> = [
        "no", "no no", "no aspetta", "no fermati", "no basta", "lascia stare", "no lascia stare",
        "lascia perdere", "annulla", "non importa",
    ]

    private static let ringraziamenti: Set<String> = ["grazie", "grazie mille"]

    private static let passoFatto: Set<String> = [
        "fatto", "ho fatto", "l ho fatto", "già fatto", "tutto fatto", "sì fatto", "sì ho fatto", "fatto tutto",
        "ecco fatto", "finito", "ho finito", "ci sono", "sì ci sono", "eccomi", "a posto", "tutto a posto", "perfetto",
        "fatto e adesso", "fatto e ora", "fatto e poi", "fatto adesso", "e adesso", "e ora", "e poi", "adesso", "poi",
        "ho fatto e adesso", "ho fatto e ora", "avanti", "vai avanti", "andiamo avanti", "continua",
        "prossimo", "prossimo passo", "passo successivo", "il prossimo",
    ]

    // MARK: Parti

    private static let cortesie: Set<String> = ["mascamagic", "per", "favore", "piacere", "ora", "adesso", "subito", "dai", "ehi", "ok", "allora"]

    /// Minuscole, senza punteggiatura e senza parole di cortesia in testa e in coda.
    static func pulisci(_ text: String) -> [String] {
        var parole = text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "'", with: "' ")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "'")).inverted)
            .filter { !$0.isEmpty }
        while let prima = parole.first, cortesie.contains(prima) { parole.removeFirst() }
        while let ultima = parole.last, cortesie.contains(ultima) || ultima == "grazie" { parole.removeLast() }
        return parole
    }

    private static func senza(prefissi: [String], _ frase: String) -> String {
        for p in prefissi where frase.hasPrefix(p + " ") { return String(frase.dropFirst(p.count + 1)) }
        return frase
    }

    private static func fatto(_ frase: String, _ azioni: AssistantAction...) -> AssistantReply {
        let passi = azioni.enumerated().map { AssistantStep(id: $0.offset + 1, text: "", action: $0.element) }
        return AssistantReply(mood: .fatto, say: frase, steps: passi)
    }

    private static let nuovoMessaggio: Set<String> = {
        let posta = ["apri le mail", "apri la mail", "apri mail", "apri la posta", "apri le email", "apri l' email"]
        let crea = ["crea", "fai", "scrivi", "prepara", "apri"]
        let cosa = ["un nuovo messaggio", "un messaggio nuovo", "una nuova mail", "una nuova email", "una mail nuova", "una mail", "una email", "un' email"]
        var frasi: Set<String> = ["nuovo messaggio", "nuova mail", "nuova email"]
        for c in crea {
            for x in cosa {
                frasi.insert("\(c) \(x)")
                for p in posta { frasi.insert("\(p) e \(c) \(x)") }
            }
        }
        return frasi
    }()

    private static let scansione: Set<String> = [
        "scansiona", "fai una scansione", "voglio fare una scansione", "apri la scansione", "apri scansione",
        "devo fare una scansione", "fammi fare una scansione",
    ]

    /// Solo tasti che non possono inviare né cancellare un documento: l'invio resta al modello.
    private static let tasti: [String: AssistantKey] = [
        "copia": .copia, "incolla": .incolla, "taglia": .taglia,
        "seleziona tutto": .selezionatutto, "salva": .salva,
        "tab": .tab, "esc": .esc, "spazio": .spazio,
        "chiudi la scheda": .chiudischeda, "chiudi questa scheda": .chiudischeda,
        "riduci la finestra": .riducifinestra, "riduci a icona": .riducifinestra, "abbassa la finestra": .riducifinestra,
        "torna indietro di un passo": .annulla, "annulla l' ultima cosa": .annulla,
    ]

    /// Tanti modi di dire la stessa cosa: «chiudi la finestra», «premi il tasto rosso», «il tasto
    /// rosso chiudi», «chiudi questa», «il pallino giallo». Vale solo se non c'è altro nella frase:
    /// «chiudi la finestra di Safari» o «non chiudere» vanno al modello.
    private static func sullaFinestra(_ parole: [String]) -> AssistantKey? {
        guard parole.allSatisfy({ paroleFinestra.contains($0) }) else { return nil }
        let dette = Set(parole)
        let tasto = !dette.isDisjoint(with: ["tasto", "pulsante", "bottone", "pallino"])
        if tasto, dette.contains("giallo"), !dette.contains("rosso") { return .riducifinestra }
        if tasto, dette.contains("rosso"), !dette.contains("giallo") { return .chiudifinestra }
        let chiudi = !dette.isDisjoint(with: ["chiudi", "chiudere", "chiudimi", "chiudila"])
        if chiudi, !dette.isDisjoint(with: ["finestra", "questa", "quella", "chiudila"]), dette.isDisjoint(with: ["rosso", "giallo"]) {
            return .chiudifinestra
        }
        return nil
    }

    private static let paroleFinestra: Set<String> = [
        "chiudi", "chiudere", "chiudimi", "chiudila", "premi", "premere", "clicca", "cliccare", "schiaccia", "usa", "puoi",
        "il", "la", "sul", "su", "col", "con", "in", "alto", "a", "sinistra", "e", "finestra", "aperta", "davanti",
        "questa", "quella", "tasto", "pulsante", "bottone", "pallino", "rosso", "giallo",
    ]

    /// Parole che dopo «scrivi» indicano una richiesta da comporre, non un testo da battere.
    private static let nonLetterale: Set<String> = [
        "un", "una", "uno", "un'", "a", "al", "alla", "allo", "ai", "agli", "alle", "all'", "che", "qualcosa", "il", "la", "lo", "l'", "le", "i", "gli",
        "mail", "email", "messaggio", "lettera", "risposta", "di", "del", "della", "in", "nel", "nella", "su", "sul", "come", "cosa", "per", "tu", "mi", "ti", "gli", "qui",
    ]

    private static func scrivi(_ originale: String, parole: [String], nelMessaggio: Bool) -> AssistantReply? {
        guard let verbo = parole.first, ["scrivi", "scrivimi", "digita", "batti"].contains(verbo) else { return nil }
        let resto = Array(parole.dropFirst())
        guard let prima = resto.first, !nonLetterale.contains(prima), resto.count <= 8 else { return nil }
        // Il testo si prende dall'originale, per tenere maiuscole e punteggiatura dette.
        guard let inizio = originale.range(of: verbo, options: .caseInsensitive) else { return nil }
        var testo = String(originale[inizio.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        for coda in [" per favore", " grazie"] where testo.lowercased().hasSuffix(coda) {
            testo = String(testo.dropLast(coda.count))
        }
        testo = testo.trimmingCharacters(in: CharacterSet(charactersIn: " :,"))
        guard !testo.isEmpty else { return nil }
        return fatto("Scritto!", .typeText(testo, inMainText: nelMessaggio))
    }

    /// Modi di dire → nomi possibili dell'app (si usa il primo che è installato).
    private static let nomiDetti: [String: [String]] = [
        "mail": ["Mail"], "posta": ["Mail"], "email": ["Mail"], "posta elettronica": ["Mail"],
        "internet": ["Safari"], "safari": ["Safari"], "browser": ["Safari"],
        "foto": ["Photos", "Foto"], "note": ["Notes", "Note"], "calendario": ["Calendar", "Calendario"],
        "musica": ["Music", "Musica"], "mappe": ["Maps", "Mappe"], "messaggi": ["Messages", "Messaggi"],
        "calcolatrice": ["Calculator", "Calcolatrice"], "contatti": ["Contacts", "Contatti"],
        "promemoria": ["Reminders", "Promemoria"], "anteprima": ["Preview", "Anteprima"],
        "impostazioni": ["System Settings", "Impostazioni di Sistema", "System Preferences"],
        "impostazioni di sistema": ["System Settings", "Impostazioni di Sistema", "System Preferences"],
        "word": ["Microsoft Word"], "excel": ["Microsoft Excel"], "chrome": ["Google Chrome"],
        "meteo": ["Weather", "Meteo"], "orologio": ["Clock", "Orologio"], "libri": ["Books", "Libri"],
    ]

    private static let articoli: Set<String> = ["il", "lo", "la", "i", "gli", "le", "l'", "mio", "mia", "miei", "mie", "app", "programma", "cartella", "della", "delle", "dei", "di"]

    private static func apri(_ parole: [String], apps: [String]) -> AssistantReply? {
        let nome = parole.filter { !articoli.contains($0) }.joined(separator: " ")
        guard !nome.isEmpty else { return nil }
        if let cartella = AssistantFolder(rawValue: nome == "scaricati" ? "download" : nome) {
            return fatto("Ecco.", .openFolder(cartella))
        }
        if let app = apps.first(where: { $0.lowercased() == nome }) {
            return fatto("Ecco \(app).", .openApp(name: app))
        }
        if let candidati = nomiDetti[nome],
           let app = candidati.first(where: { c in apps.contains { $0.lowercased() == c.lowercased() } }) {
            return fatto("Ecco.", .openApp(name: app))
        }
        return nil
    }
}
