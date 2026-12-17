import Testing
import Foundation
@testable import MascaMagicCore

/// Trasporto finto: registra corpi e intestazioni, risponde con la coda.
actor AssistantFakeTransport: AssistantTransport {
    enum Voce: Sendable {
        case risposta(Int, String)
        case errore(String)
    }
    struct ErroreFinto: Error, LocalizedError {
        let testo: String
        var errorDescription: String? { testo }
    }

    private var coda: [Voce]
    private(set) var corpi: [Data] = []
    private(set) var intestazioni: [[String: String]] = []

    init(_ coda: [Voce]) { self.coda = coda }

    func send(body: Data, headers: [String: String]) async throws -> AssistantHTTPResponse {
        corpi.append(body)
        intestazioni.append(headers)
        guard !coda.isEmpty else { throw ErroreFinto(testo: "coda vuota") }
        switch coda.removeFirst() {
        case .risposta(let s, let c): return AssistantHTTPResponse(status: s, body: Data(c.utf8))
        case .errore(let t): throw ErroreFinto(testo: t)
        }
    }
}

private func json(_ dati: Data) throws -> JSONValue {
    try JSONDecoder().decode(JSONValue.self, from: dati)
}

private func ok(_ testo: String, stop: String = "end_turn") -> AssistantFakeTransport.Voce {
    let t = try! String(data: JSONEncoder().encode(testo), encoding: .utf8)!
    return .risposta(200, #"{"content":[{"type":"text","text":\#(t)}],"stop_reason":"\#(stop)"}"#)
}

private let fatti = MacFacts(facts: [MacFact(label: "macOS", value: "15.7")])
private let rispostaJSON = #"{"umore":"fatto","frase":"Ecco","passi":[]}"#

struct AssistantEngineTests {
    @Test func domandaAVoceHaIlSegnoEUnaRispostaVeloce() async throws {
        let t = AssistantFakeTransport([ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "sk-test", facts: fatti, transport: t)
        _ = try await motore.ask("apri le mail", spoken: true)
        let corpo = try json(await t.corpi[0])
        #expect(corpo["output_config"]?["effort"]?.stringValue == "low")
        let blocchi = corpo["messages"]?.arrayValue?[0]["content"]?.arrayValue
        #expect(blocchi?[0]["text"]?.stringValue == "[A VOCE] apri le mail")
        #expect(corpo["system"]?.stringValue?.contains("Modalità a voce") == true)
        #expect(corpo["speed"]?.stringValue == "fast")
        #expect(corpo["tools"] == nil)
        #expect(corpo["cache_control"]?["type"]?.stringValue == "ephemeral")
    }

    @Test func seLaRichiestaVeloceERifiutataSiRiprovaConQuellaNormale() async throws {
        let t = AssistantFakeTransport([
            .risposta(400, #"{"error":{"message":"speed: not supported"}}"#), ok(rispostaJSON), ok(rispostaJSON),
        ])
        let motore = AssistantEngine(apiKey: "sk-test", facts: fatti, transport: t)
        let r = try await motore.ask("apri le mail", spoken: true)
        #expect(r.say == "Ecco")
        let secondo = try json(await t.corpi[1])
        #expect(secondo["speed"] == nil)
        #expect(secondo["output_config"]?["effort"]?.stringValue == "low")
        #expect(secondo["tools"] != nil)
        // Da lì in poi non si ritenta più la richiesta veloce.
        _ = try await motore.ask("scrivi ciao", spoken: true)
        #expect(await t.corpi.count == 3)
        #expect(try json(await t.corpi[2])["speed"] == nil)
    }

    @Test func ordineEseguitoDallAppRestaNellaConversazione() async throws {
        let t = AssistantFakeTransport([ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "sk-test", facts: fatti, transport: t)
        await motore.record(spoken: "apri le mail", reply: QuickCommand.parse("apri le mail e crea un nuovo messaggio", apps: ["Mail"])!)
        _ = try await motore.ask("scrivi a Mario che arrivo", spoken: true)
        let messaggi = try json(await t.corpi[0])["messages"]?.arrayValue
        #expect(messaggi?.count == 3)
        #expect(messaggi?[0]["content"]?.arrayValue?[0]["text"]?.stringValue == "[A VOCE] apri le mail")
        #expect(messaggi?[1]["role"]?.stringValue == "assistant")
        #expect(messaggi?[1]["content"]?.arrayValue?[0]["text"]?.stringValue?.contains("Aperto un nuovo messaggio di posta.") == true)
    }

    @Test func primaRichiestaCorpoEIntestazioni() async throws {
        let t = AssistantFakeTransport([ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "sk-test", facts: fatti, transport: t)
        let r = try await motore.ask("Come apro il Wi-Fi?", screenshotJPEG: Data([1, 2, 3]))
        #expect(r.mood == .fatto)
        #expect(r.say == "Ecco")

        let corpo = try json(await t.corpi[0])
        #expect(corpo["model"]?.stringValue == "claude-opus-5-5")
        #expect(corpo["max_tokens"] == .number(16000))
        #expect(corpo["thinking"]?["type"]?.stringValue == "adaptive")
        #expect(corpo["output_config"]?["effort"]?.stringValue == "high")
        #expect(corpo["fallbacks"]?.stringValue == "default")
        #expect(corpo["temperature"] == nil && corpo["top_p"] == nil && corpo["top_k"] == nil && corpo["tool_choice"] == nil)
        #expect(corpo["system"]?.stringValue?.contains("macOS: 15.7") == true)
        let strumento = corpo["tools"]?.arrayValue?.first
        #expect(strumento?["type"]?.stringValue == "web_search_20260318")
        #expect(strumento?["name"]?.stringValue == "web_search")
        #expect(strumento?["max_uses"] == .number(4))
        #expect(strumento?["allowed_domains"]?.arrayValue == [.string("support.apple.com")])

        let blocchi = corpo["messages"]?.arrayValue?[0]["content"]?.arrayValue
        #expect(blocchi?.count == 2)
        #expect(blocchi?[0]["type"]?.stringValue == "image")
        #expect(blocchi?[0]["source"]?["media_type"]?.stringValue == "image/jpeg")
        #expect(blocchi?[0]["source"]?["data"]?.stringValue == Data([1, 2, 3]).base64EncodedString())
        #expect(blocchi?[1]["type"]?.stringValue == "text")

        let h = await t.intestazioni[0]
        #expect(h["content-type"] == "application/json")
        #expect(h["x-api-key"] == "sk-test")
        #expect(h["anthropic-version"] == "2026-10-21")
        #expect(h["anthropic-beta"] == "server-side-fallback-2026-07-01")
    }

    @Test func chiaveVuotaNonChiamaIlTrasporto() async {
        let t = AssistantFakeTransport([ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "  ", facts: fatti, transport: t)
        await #expect(throws: AssistantError.missingKey) { try await motore.ask("ciao") }
        #expect(await t.corpi.isEmpty)
    }

    @Test func cronologiaAllaSecondaDomanda() async throws {
        let t = AssistantFakeTransport([
            .risposta(200, #"{"content":[{"type":"thinking","thinking":"hm","signature":"s"},{"type":"text","text":"{\"frase\":\"uno\"}"}],"stop_reason":"end_turn"}"#),
            ok(rispostaJSON),
        ])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        _ = try await motore.ask("prima")
        _ = try await motore.ask("seconda")
        let messaggi = try #require(try json(await t.corpi[1])["messages"]?.arrayValue)
        #expect(messaggi.count == 3)
        #expect(messaggi.map { $0["role"]?.stringValue } == ["user", "assistant", "user"])
        let attesi = try json(Data(#"[{"type":"thinking","thinking":"hm","signature":"s"},{"type":"text","text":"{\"frase\":\"uno\"}"}]"#.utf8))
        #expect(messaggi[1]["content"] == attesi)
    }

    @Test func resetSvuotaLaConversazione() async throws {
        let t = AssistantFakeTransport([ok(rispostaJSON), ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        _ = try await motore.ask("a")
        await motore.reset()
        _ = try await motore.ask("b")
        #expect(try json(await t.corpi[1])["messages"]?.arrayValue?.count == 1)
    }

    @Test func pauseTurnVieneRipreso() async throws {
        let t = AssistantFakeTransport([
            .risposta(200, #"{"content":[{"type":"server_tool_use","id":"s1","name":"web_search","input":{"query":"x"}}],"stop_reason":"pause_turn"}"#),
            ok(rispostaJSON),
        ])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        let r = try await motore.ask("x")
        #expect(r.say == "Ecco")
        let messaggi = try #require(try json(await t.corpi[1])["messages"]?.arrayValue)
        #expect(messaggi.map { $0["role"]?.stringValue } == ["user", "assistant"])
    }

    @Test func pauseTurnSenzaFineDiventaRispostaVuota() async {
        let pausa = AssistantFakeTransport.Voce.risposta(200, #"{"content":[{"type":"server_tool_use","id":"s","name":"web_search","input":{}}],"stop_reason":"pause_turn"}"#)
        let t = AssistantFakeTransport(Array(repeating: pausa, count: 10))
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        await #expect(throws: AssistantError.emptyReply) { try await motore.ask("x") }
        #expect(await t.corpi.count == 6)
    }

    @Test func testoSoloDopoLeRicerche() async throws {
        let t = AssistantFakeTransport([
            .risposta(200, #"{"content":[{"type":"text","text":"Cerco..."},{"type":"server_tool_use","id":"s","name":"web_search","input":{}},{"type":"web_search_tool_result","tool_use_id":"s","content":[]},{"type":"text","text":"{\"frase\":"},{"type":"text","text":"\"finale\"}"}],"stop_reason":"end_turn"}"#),
        ])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        #expect(try await motore.ask("x").say == "finale")
    }

    @Test func rifiutoPulisceLaCronologia() async throws {
        let t = AssistantFakeTransport([
            .risposta(200, #"{"content":[],"stop_reason":"refusal"}"#),
            ok(rispostaJSON),
        ])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        await #expect(throws: AssistantError.refused) { try await motore.ask("x") }
        _ = try await motore.ask("y")
        #expect(try json(await t.corpi[1])["messages"]?.arrayValue?.count == 1)
    }

    @Test func erroriHTTP() async {
        func prova(_ stato: Int, _ corpo: String) async -> AssistantError? {
            let t = AssistantFakeTransport([.risposta(stato, corpo)])
            let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
            do { _ = try await motore.ask("x"); return nil } catch { return error }
        }
        #expect(await prova(401, "{}") == .invalidKey)
        #expect(await prova(403, "{}") == .invalidKey)
        #expect(await prova(429, #"{"error":{"message":"rate"}}"#) == .limitReached)
        #expect(await prova(400, #"{"error":{"message":"Your credit balance is too low"}}"#) == .limitReached)
        #expect(await prova(400, #"{"error":{"message":"bad field"}}"#) == .server(400, "bad field"))
        #expect(await prova(500, #"{"error":{"message":"boom"}}"#) == .server(500, "boom"))
        #expect(await prova(529, #"{"error":{"message":"overloaded"}}"#) == .server(529, "overloaded"))
    }

    @Test func erroreDiReteEPuoiRiprovare() async throws {
        let t = AssistantFakeTransport([.errore("offline"), ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        await #expect(throws: AssistantError.network("offline")) { try await motore.ask("x") }
        _ = try await motore.ask("x")
        #expect(try json(await t.corpi[1])["messages"]?.arrayValue?.count == 1)
    }

    @Test func erroreServerPulisceLaCronologia() async throws {
        let t = AssistantFakeTransport([.risposta(500, "{}"), ok(rispostaJSON)])
        let motore = AssistantEngine(apiKey: "k", facts: fatti, transport: t)
        _ = try? await motore.ask("x")
        _ = try await motore.ask("x")
        #expect(try json(await t.corpi[1])["messages"]?.arrayValue?.count == 1)
    }

    @Test func erroriHannoDescrizioneInItaliano() {
        let tutti: [AssistantError] = [.missingKey, .invalidKey, .limitReached, .network("x"), .server(500, "x"), .refused, .emptyReply]
        #expect(tutti.allSatisfy { $0.errorDescription?.isEmpty == false })
    }

    @Test func promptContieneFattiEPannelli() {
        let p = AssistantPrompt.system(facts: fatti)
        #expect(p.contains("macOS: 15.7"))
        #expect(p.contains("account-internet"))
        #expect(p.contains("support.apple.com"))
    }
}
