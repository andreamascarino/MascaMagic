import Foundation

/// Espressioni del cappello.
public enum HatMood: String, Sendable, CaseIterable, Codable {
    case contento, penso, capito, occhiolino, scusa, sorpreso, guardo, fatto
    case dubbio, attenzione, grazie, ridere, magia, ciao, leggo, attesa, dormo, ascolto, parlo, senzaRete

    /// Gli umori che il modello può scegliere; gli altri li decide l'app.
    public static let perIlModello: [HatMood] = [
        .contento, .penso, .capito, .occhiolino, .scusa, .sorpreso,
        .fatto, .dubbio, .attenzione, .grazie, .ridere, .magia
    ]

    /// Vero se in questo umore il cappello ha gli occhiali sugli occhi.
    public var portaGliOcchiali: Bool {
        switch self {
        case .leggo, .attesa, .parlo, .scusa, .sorpreso, .senzaRete, .attenzione: true
        default: false
        }
    }
}

/// Cartelle che il cappello può aprire.
public enum AssistantFolder: String, Sendable, CaseIterable {
    case download, documenti, scrivania, immagini, applicazioni
}

/// Funzioni dell'app stessa, che l'assistente propone e apre invece di spiegare altre strade.
public enum AssistantFeature: String, Sendable, CaseIterable {
    case scansione, converti, cerca
}

/// Tasti e scorciatoie che l'assistente può premere nell'app davanti (solo in modalità a voce).
public enum AssistantKey: String, Sendable, CaseIterable {
    case invio, tab, cancella, esc, spazio
    case su, giu, sinistra, destra
    case nuovo, salva, copia, incolla, taglia, annulla, selezionatutto
    /// Sulla finestra davanti (o sull'app): basta l'Accessibilità, non serve vedere lo schermo.
    case chiudifinestra, chiudischeda, riducifinestra, esciapp

    /// Vero per i comandi sulla finestra: se davanti c'è MascaMagic, valgono per quella dell'app dietro.
    public var actsOnWindow: Bool {
        switch self {
        case .chiudifinestra, .chiudischeda, .riducifinestra, .esciapp: true
        default: false
        }
    }
}

/// Cosa può aprire il cappello al posto della persona.
public enum AssistantAction: Sendable, Hashable {
    /// `pane` è una chiave di `AssistantSettingsPanes`.
    case openSettings(pane: String)
    case openApp(name: String)
    case openFolder(AssistantFolder)
    /// Solo https.
    case openWebPage(URL)
    /// Una schermata di MascaMagic stesso.
    case openFeature(AssistantFeature)
    /// Nuovo messaggio di posta, con quello che si sa già (anche tutto vuoto).
    case newMail(to: String, subject: String, body: String)
    /// Batte il testo nell'app davanti; con `inMainText` prima mette il cursore nella zona di testo principale.
    case typeText(String, inMainText: Bool)
    case pressKey(AssistantKey)
    /// Clic del mouse: `name` è la scritta di ciò che si preme; `x` e `y` sono il punto in
    /// millesimi della schermata (0…1000), se il modello l'ha vista.
    case click(name: String, x: Double?, y: Double?, double: Bool)

    /// Cosa è stato fatto, in poche parole: resta nella conversazione quando l'app esegue da sola.
    public var riassunto: String {
        switch self {
        case .openSettings(let pane): "Aperte le Impostazioni: \(pane)."
        case .openApp(let name): "Aperta l'app \(name)."
        case .openFolder(let folder): "Aperta la cartella \(folder.rawValue)."
        case .openWebPage(let url): "Aperta la pagina \(url.absoluteString)."
        case .openFeature(let feature): "Aperta la schermata \(feature.rawValue) di MascaMagic."
        case .newMail: "Aperto un nuovo messaggio di posta."
        case .typeText(let text, _): "Scritto: \(text)"
        case .pressKey(let key): "Premuto il tasto \(key.rawValue)."
        case .click(let name, _, _, _): "Premuto «\(name)»."
        }
    }

    /// Vero per le azioni che agiscono dentro un'altra app (servono i permessi di Accessibilità).
    public var controlsOtherApps: Bool {
        switch self {
        case .typeText, .pressKey, .click: true
        default: false
        }
    }
}

public struct AssistantStep: Sendable, Hashable, Identifiable {
    public let id: Int
    public let text: String
    public let detail: String?
    public let action: AssistantAction?
    public let actionLabel: String?

    public init(id: Int, text: String, detail: String? = nil, action: AssistantAction? = nil, actionLabel: String? = nil) {
        self.id = id
        self.text = text
        self.detail = detail
        self.action = action
        self.actionLabel = actionLabel
    }
}

public struct AssistantReply: Sendable, Hashable {
    public let mood: HatMood
    public let say: String
    public let steps: [AssistantStep]
    /// In modalità a voce: la persona ha salutato («ok grazie») e l'ascolto si chiude.
    public let done: Bool
    /// In modalità a voce: dopo le azioni il modello vuole rivedere lo schermo e proseguire.
    public let continues: Bool

    public init(mood: HatMood, say: String, steps: [AssistantStep], done: Bool = false, continues: Bool = false) {
        self.mood = mood
        self.say = say
        self.steps = steps
        self.done = done
        self.continues = continues
    }

    /// Parole che indicano un'azione da non fare mai senza che la persona l'abbia chiesta.
    public static let paroleDelicate = [
        "invia", "invio", "manda", "spedisci", "send", "elimina", "cancella", "rimuovi", "svuota", "delete",
        "paga", "acquista", "compra", "ordina", "conferma", "buy", "pay", "inizializza", "formatta",
    ]

    /// Vero se il nome di ciò che si vuole premere è delicato e la persona non l'ha chiesto con parole sue.
    public static func servePermesso(perPremere nome: String, richiesta: String) -> Bool {
        let n = nome.lowercased()
        guard paroleDelicate.contains(where: { n.contains($0) }) else { return false }
        let r = richiesta.lowercased()
        return !paroleDelicate.contains(where: { r.contains($0) })
    }
}

public struct MacFact: Sendable, Hashable {
    public let label: String
    public let value: String
    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

public struct MacFacts: Sendable, Hashable {
    public var facts: [MacFact]
    public init(facts: [MacFact]) { self.facts = facts }

    /// Una riga «etichetta: valore» per ogni fatto.
    public var promptText: String {
        facts.map { "\($0.label): \($0.value)" }.joined(separator: "\n")
    }
}

public enum AssistantSettingsPanes {
    private static let prefisso = "x-apple.systempreferences:"

    public static let urls: [String: String] = {
        let voci: [(String, String)] = [
            ("wifi", "com.apple.wifi-settings-extension"),
            ("bluetooth", "com.apple.BluetoothSettings"),
            ("rete", "com.apple.Network-Settings.extension"),
            ("stampanti", "com.apple.Print-Scan-Settings.extension"),
            ("schermo", "com.apple.Displays-Settings.extension"),
            ("suono", "com.apple.Sound-Settings.extension"),
            ("generali", "com.apple.systempreferences.GeneralSettings"),
            ("aggiornamento", "com.apple.Software-Update-Settings.extension"),
            ("aspetto", "com.apple.Appearance-Settings.extension"),
            ("sfondo", "com.apple.Wallpaper-Settings.extension"),
            ("batteria", "com.apple.Battery-Settings.extension"),
            ("tastiera", "com.apple.Keyboard-Settings.extension"),
            ("mouse", "com.apple.Mouse-Settings.extension"),
            ("trackpad", "com.apple.Trackpad-Settings.extension"),
            ("account-internet", "com.apple.Internet-Accounts-Settings.extension"),
            ("utenti", "com.apple.Users-Groups-Settings.extension"),
            ("privacy", "com.apple.settings.PrivacySecurity.extension"),
            ("notifiche", "com.apple.Notifications-Settings.extension"),
            ("accessibilita", "com.apple.Accessibility-Settings.extension"),
            ("data-ora", "com.apple.Date-Time-Settings.extension"),
            ("condivisione", "com.apple.Sharing-Settings.extension"),
            ("spazio", "com.apple.settings.Storage"),
        ]
        return Dictionary(uniqueKeysWithValues: voci.map { ($0.0, prefisso + $0.1) })
    }()

    public static func url(for pane: String) -> URL? {
        urls[pane].flatMap { URL(string: $0) }
    }
}

public enum AssistantError: Error, Sendable, Hashable, LocalizedError {
    case missingKey
    case invalidKey
    case limitReached
    case network(String)
    case server(Int, String)
    case refused
    case emptyReply

    public var errorDescription: String? {
        switch self {
        case .missingKey:
            return "Manca la chiave per parlare con MascaMagic. Chiedi a chi ti ha installato l'app di inserirla."
        case .invalidKey:
            return "La chiave di MascaMagic non funziona. Controlla di averla scritta giusta."
        case .limitReached:
            return "MascaMagic ha finito i gettoni per oggi. Riprova più tardi o chiedi aiuto a un familiare."
        case .network:
            return "Non riesco a collegarmi a internet. Controlla che il Wi-Fi sia acceso e riprova."
        case .server:
            return "MascaMagic ha un problema in questo momento. Riprova tra qualche minuto."
        case .refused:
            return "Su questa domanda MascaMagic preferisce non rispondere. Prova a chiederla in un altro modo."
        case .emptyReply:
            return "MascaMagic non ha trovato niente da dire. Prova a rifare la domanda."
        }
    }
}

public struct AssistantHTTPResponse: Sendable {
    public let status: Int
    public let body: Data
    public init(status: Int, body: Data) {
        self.status = status
        self.body = body
    }
}

/// POST a https://api.anthropic.com/v1/messages; lo implementa l'app.
public protocol AssistantTransport: Sendable {
    func send(body: Data, headers: [String: String]) async throws -> AssistantHTTPResponse
}
