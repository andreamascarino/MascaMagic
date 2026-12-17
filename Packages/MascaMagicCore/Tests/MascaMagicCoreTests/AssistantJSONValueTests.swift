import Testing
import Foundation
@testable import MascaMagicCore

struct AssistantJSONValueTests {
    @Test func andataERitornoConserva() throws {
        let testo = #"{"a":[1,2.5,true,null,"x"],"b":{"c":"d"}}"#
        let v = try JSONDecoder().decode(JSONValue.self, from: Data(testo.utf8))
        let dati = try JSONEncoder().encode(v)
        let v2 = try JSONDecoder().decode(JSONValue.self, from: dati)
        #expect(v == v2)
        #expect(v["b"]?["c"]?.stringValue == "d")
        #expect(v["a"]?.arrayValue?.count == 5)
    }

    @Test func interiSenzaPuntoZero() throws {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        let dati = try e.encode(JSONValue.object(["n": .number(16000), "f": .number(2.5), "b": .bool(true)]))
        #expect(String(data: dati, encoding: .utf8) == #"{"b":true,"f":2.5,"n":16000}"#)
    }

    @Test func boolNonDiventaNumero() throws {
        let v = try JSONDecoder().decode(JSONValue.self, from: Data("[true,1]".utf8))
        #expect(v == .array([.bool(true), .number(1)]))
    }
}
