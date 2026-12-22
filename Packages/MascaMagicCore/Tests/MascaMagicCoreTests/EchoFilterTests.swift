import Testing
@testable import MascaMagicCore

@Suite struct EchoFilterTests {
    private let voce = "Ecco il nuovo messaggio. Adesso premi il tasto rosso in alto a sinistra, poi torna da MascaMagic."

    @Test func seTaceTuttoÈDellaPersona() {
        let r = EchoFilter.filter("Apri le mail", spoken: "")
        #expect(r.words == "Apri le mail")
        #expect(r.isCertain)
    }

    @Test func laSuaVoceNonConta() {
        #expect(EchoFilter.filter("ecco il nuovo messaggio adesso premi il tasto", spoken: voce).words.isEmpty)
        // Parole storpiate dal riconoscimento e nome spezzato in due.
        #expect(EchoFilter.filter("ecco un nuovo messaggio adesso premi il testo rosso", spoken: voce).words.isEmpty)
        #expect(EchoFilter.filter("poi torna da masca magic", spoken: voce).words.isEmpty)
    }

    @Test func unaParolaStranaNonInterrompe() {
        #expect(EchoFilter.filter("ecco", spoken: voce).words.isEmpty)
        #expect(EchoFilter.filter("ecco il nuovo messaggio boh", spoken: voce).words.isEmpty)
    }

    @Test func chiParlaSopraVieneSentito() {
        let r = EchoFilter.filter("ecco il nuovo messaggio voglio scrivere a Marco", spoken: voce)
        #expect(r.words == "voglio scrivere a Marco")
        #expect(r.start == 4)
        #expect(r.isCertain)
    }

    @Test func bastaUnaParolaForte() {
        let r = EchoFilter.filter("ecco il nuovo messaggio aspetta", spoken: voce)
        #expect(r.words == "aspetta")
        #expect(r.isCertain)
        #expect(EchoFilter.filter("Stop.", spoken: voce).isCertain)
        #expect(EchoFilter.filter("Sì", spoken: voce).isCertain)
        // «si» senza accento è quasi sempre un pezzo di frase.
        #expect(EchoFilter.filter("si", spoken: voce).words.isEmpty)
    }

    @Test func dueParoleNuoveAspettanoConferma() {
        let r = EchoFilter.filter("ecco il nuovo messaggio domani mattina", spoken: voce)
        #expect(r.words == "domani mattina")
        #expect(!r.isCertain)
    }

    @Test func dopoIlConfineSiTieneTutto() {
        let sentito = "ecco il nuovo messaggio aspetta premi il tasto rosso"
        #expect(EchoFilter.filter(sentito, spoken: voce, settled: 4).words == "aspetta premi il tasto rosso")
        #expect(EchoFilter.wordCount(sentito) == 9)
    }

    @Test func ordiniPerFermareIlLavoro() {
        for frase in ["Aspetta", "Fermati!", "No", "no no", "stop", "lascia stare", "Ok basta", "MascaMagic fermati", "zitto", "aspetta un attimo"] {
            #expect(QuickCommand.isStop(frase), "\(frase)")
        }
        for frase in ["aspetta scrivi a Marco", "no apri Safari", "grazie", "chiudi", ""] {
            #expect(!QuickCommand.isStop(frase), "\(frase)")
        }
        // Se stava solo parlando, «no» può essere la risposta a «Lo invio?».
        #expect(!QuickCommand.isStop("no", working: false))
        #expect(QuickCommand.isStop("aspetta", working: false))
    }
}
