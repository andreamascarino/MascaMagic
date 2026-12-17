import Foundation

/// Motore del cappello: tiene la conversazione e parla con l'API Messages.
public actor AssistantEngine {
    private let apiKey: String
    private let facts: MacFacts
    private let transport: any AssistantTransport
    private let model: String
    /// Cronologia in sola aggiunta: i messaggi già inviati non si toccano mai.
    private var history: [JSONValue] = []

    private static let massimoRipresePausa = 5
    /// Vero dopo che l'API ha rifiutato la richiesta veloce: da lì in poi si manda quella normale.
    private var veloceRifiutata = false

    public init(apiKey: String, facts: MacFacts, transport: any AssistantTransport, model: String = "claude-opus-5-5") {
        self.apiKey = apiKey
        self.facts = facts
        self.transport = transport
        self.model = model
    }

    /// Svuota la conversazione.
    public func reset() {
        history.removeAll()
    }

    /// Segno messo davanti alle domande fatte a voce: il prompt spiega cosa cambia.
    public static let segnoVoce = "[A VOCE] "

    /// `spoken`: la domanda arriva dal microfono; l'assistente esegue da solo e deve rispondere in fretta.
    public func ask(_ text: String, screenshotJPEG: Data? = nil, spoken: Bool = false) async throws(AssistantError) -> AssistantReply {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw .missingKey
        }
        let inizio = history.count

        var blocchi: [JSONValue] = []
        if let jpeg = screenshotJPEG {
            blocchi.append(.object([
                "type": .string("image"),
                "source": .object([
                    "type": .string("base64"),
                    "media_type": .string("image/jpeg"),
                    "data": .string(jpeg.base64EncodedString()),
                ]),
            ]))
        }
        blocchi.append(.object(["type": .string("text"), "text": .string(spoken ? Self.segnoVoce + text : text)]))
        history.append(.object(["role": .string("user"), "content": .array(blocchi)]))

        do throws(AssistantError) {
            return try await conversa(veloce: spoken)
        } catch {
            // In caso di errore si toglie quanto aggiunto, così si può riprovare.
            history.removeSubrange(inizio...)
            throw error
        }
    }

    /// Segna nella conversazione un ordine a voce che l'app ha eseguito da sola, senza il modello,
    /// così le domande successive sanno cosa è già stato fatto.
    public func record(spoken text: String, reply: AssistantReply) {
        let passi = reply.steps.compactMap(\.action).map { JSONValue.object(["testo": .string($0.riassunto)]) }
        let fatta = JSONValue.object(["umore": .string("fatto"), "frase": .string(reply.say), "passi": .array(passi)])
        guard let dati = try? encoder().encode(fatta), let testo = String(data: dati, encoding: .utf8) else { return }
        history.append(.object(["role": .string("user"), "content": .array([
            .object(["type": .string("text"), "text": .string(Self.segnoVoce + text)]),
        ])]))
        history.append(.object(["role": .string("assistant"), "content": .array([
            .object(["type": .string("text"), "text": .string(testo)]),
        ])]))
    }

    /// `veloce`: ordine a voce. Poco ragionamento, uscita rapida, niente ricerca in rete.
    private func conversa(veloce: Bool) async throws(AssistantError) -> AssistantReply {
        var riprese = 0
        while true {
            let risposta: JSONValue
            if veloce && !veloceRifiutata {
                do throws(AssistantError) {
                    risposta = try await invia(veloce: true)
                } catch {
                    // Se l'API non accetta la richiesta veloce (400) o il suo limite è pieno (429),
                    // si riprova subito con quella normale.
                    switch error {
                    case .server(400, _): veloceRifiutata = true
                    case .limitReached: break
                    default: throw error
                    }
                    risposta = try await invia(veloce: false, effort: "low")
                }
            } else {
                risposta = try await invia(veloce: false, effort: veloce ? "low" : "high")
            }
            let contenuto = risposta["content"]?.arrayValue ?? []
            let motivo = risposta["stop_reason"]?.stringValue

            history.append(.object(["role": .string("assistant"), "content": .array(contenuto)]))

            if motivo == "refusal" { throw .refused }
            if motivo == "pause_turn" {
                if riprese >= Self.massimoRipresePausa { throw .emptyReply }
                riprese += 1
                continue
            }

            let testo = Self.testoFinale(contenuto)
            if testo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw .emptyReply }
            return AssistantReplyParser.parse(testo)
        }
    }

    private func invia(veloce: Bool, effort: String = "low") async throws(AssistantError) -> JSONValue {
        var richiesta: [String: JSONValue] = [
            "model": .string(model),
            "max_tokens": .number(16000),
            "system": .string(AssistantPrompt.system(facts: facts)),
            "messages": .array(history),
            "thinking": .object(["type": .string("adaptive")]),
            "output_config": .object(["effort": .string(effort)]),
            "fallbacks": .string("default"),
        ]
        if veloce {
            // Ordine a voce: modalità rapida del modello, niente ricerca in rete (un ordine
            // non ne ha bisogno) e la parte fissa della richiesta riusata dalla volta prima.
            richiesta["speed"] = .string("fast")
            richiesta["max_tokens"] = .number(4000)
            richiesta["cache_control"] = .object(["type": .string("ephemeral")])
        } else {
            richiesta["tools"] = .array([.object([
                "type": .string("web_search_20260318"),
                "name": .string("web_search"),
                "max_uses": .number(4),
                "allowed_domains": .array([.string("support.apple.com")]),
            ])])
        }
        let corpo: Data
        do {
            corpo = try encoder().encode(JSONValue.object(richiesta))
        } catch {
            throw .network(error.localizedDescription)
        }
        let intestazioni = [
            "content-type": "application/json",
            "x-api-key": apiKey,
            "anthropic-version": "2026-10-21",
            "anthropic-beta": "server-side-fallback-2026-07-01",
        ]

        let risposta: AssistantHTTPResponse
        do {
            risposta = try await transport.send(body: corpo, headers: intestazioni)
        } catch {
            if let e = error as? AssistantError { throw e }
            throw .network(error.localizedDescription)
        }

        let json = try? JSONDecoder().decode(JSONValue.self, from: risposta.body)
        guard (200..<300).contains(risposta.status) else {
            throw Self.errore(status: risposta.status, json: json, corpo: risposta.body)
        }
        guard let json else { throw .emptyReply }
        return json
    }

    private func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }

    private static func errore(status: Int, json: JSONValue?, corpo: Data) -> AssistantError {
        let messaggio = json?["error"]?["message"]?.stringValue
            ?? String(data: corpo, encoding: .utf8)
            ?? ""
        let minuscolo = messaggio.lowercased()
        switch status {
        case 401, 403:
            return .invalidKey
        case 429:
            return .limitReached
        case 400 where minuscolo.contains("credit") || minuscolo.contains("billing") || minuscolo.contains("spend"):
            return .limitReached
        default:
            return .server(status, messaggio)
        }
    }

    /// Testo dopo l'ultimo blocco che non è testo né ragionamento (cioè dopo le ricerche).
    static func testoFinale(_ contenuto: [JSONValue]) -> String {
        func tipo(_ b: JSONValue) -> String { b["type"]?.stringValue ?? "" }
        let ultimoStrumento = contenuto.lastIndex { !["text", "thinking", "redacted_thinking"].contains(tipo($0)) }
        let dopo = ultimoStrumento.map { contenuto.index(after: $0) } ?? contenuto.startIndex
        return contenuto[dopo...]
            .filter { tipo($0) == "text" }
            .compactMap { $0["text"]?.stringValue }
            .joined()
    }
}
