import Testing
@testable import MascaMagicCore

struct QuickCommandTests {
    private let apps = ["Mail", "Safari", "Photos", "Pages", "System Settings", "Microsoft Word"]

    private func azioni(_ testo: String, dopoPosta: Bool = false) -> [AssistantAction]? {
        QuickCommand.parse(testo, apps: apps, afterNewMail: dopoPosta)?.steps.compactMap(\.action)
    }

    @Test func apreLePostaEUnNuovoMessaggio() {
        let vuoto = AssistantAction.newMail(to: "", subject: "", body: "")
        #expect(azioni("Apri le mail e crea un nuovo messaggio") == [vuoto])
        #expect(azioni("apri la posta e scrivi una nuova mail, per favore") == [vuoto])
        #expect(azioni("MascaMagic, nuovo messaggio") == [vuoto])
        #expect(azioni("crea un'email") == [vuoto])
    }

    @Test func scriveIlTestoDetto() {
        #expect(azioni("Scrivi ciao") == [.typeText("ciao", inMainText: false)])
        #expect(azioni("scrivi Ciao Mario, come stai?", dopoPosta: true) == [.typeText("Ciao Mario, come stai?", inMainText: true)])
        #expect(azioni("scrivi ciao per favore") == [.typeText("ciao", inMainText: false)])
    }

    @Test func leRichiesteDaComporreVannoAlModello() {
        #expect(azioni("scrivi una mail a Mario per dirgli che arrivo") == nil)
        #expect(azioni("scrivi a Mario che arrivo domani") == nil)
        #expect(azioni("scrivi che sono in ritardo") == nil)
        #expect(azioni("scrivi") == nil)
    }

    @Test func apreAppECartelle() {
        #expect(azioni("apri Safari") == [.openApp(name: "Safari")])
        #expect(azioni("apri le mail") == [.openApp(name: "Mail")])
        #expect(azioni("aprimi le foto") == [.openApp(name: "Photos")])
        #expect(azioni("apri le impostazioni") == [.openApp(name: "System Settings")])
        #expect(azioni("apri word") == [.openApp(name: "Microsoft Word")])
        #expect(azioni("apri la cartella documenti") == [.openFolder(.documenti)])
        #expect(azioni("apri i download") == [.openFolder(.download)])
    }

    @Test func ciòCheNonConosceVaAlModello() {
        #expect(azioni("apri il file della bolletta") == nil)
        #expect(azioni("apri Photoshop") == nil)
        #expect(azioni("come faccio a stampare?") == nil)
        #expect(azioni("premi invio") == nil)
        #expect(azioni("invia il messaggio") == nil)
        #expect(azioni("cancella tutto") == nil)
        #expect(azioni("ok grazie") == nil)
        #expect(azioni("") == nil)
    }

    @Test func chiudeLaFinestraSenzaIlModello() {
        #expect(azioni("Chiudi la finestra") == [.pressKey(.chiudifinestra)])
        #expect(azioni("chiudi questa finestra per favore") == [.pressKey(.chiudifinestra)])
        for t in ["Il tasto rosso chiudi", "premi il tasto rosso", "clicca sul pallino rosso in alto a sinistra", "chiudi questa", "chiudila", "puoi chiudere la finestra?"] {
            #expect(azioni(t) == [.pressKey(.chiudifinestra)], "\(t)")
        }
        #expect(azioni("premi il tasto giallo") == [.pressKey(.riducifinestra)])
        for t in ["non chiudere la finestra", "chiudi", "chiudi Mail", "il tasto", "premi la finestra", "premi il tasto rosso di Mail"] {
            #expect(azioni(t) == nil, "\(t)")
        }
        #expect(azioni("chiudi la scheda") == [.pressKey(.chiudischeda)])
        #expect(azioni("chiudi la finestra di Safari") == nil)
        #expect(!QuickCommand.isGoodbye("chiudi la finestra"))
    }

    @Test func tastiSempliciEScansione() {
        #expect(azioni("incolla") == [.pressKey(.incolla)])
        #expect(azioni("premi tab") == [.pressKey(.tab)])
        #expect(azioni("seleziona tutto") == [.pressKey(.selezionatutto)])
        #expect(azioni("fai una scansione") == [.openFeature(.scansione)])
    }

    @Test func riconosceQuandoSiVuoleChiudere() {
        for t in ["Ok chiudi", "ok, grazie!", "Grazie MascaMagic", "grazie masca magic", "Grazie mascara magica", "chiudi MascaMagic", "va bene grazie", "Basta così"] {
            #expect(QuickCommand.isGoodbye(t), "\(t)")
        }
        for t in ["chiudi la finestra", "ok", "MascaMagic", "scrivi grazie", "grazie a Mario per il regalo", "va bene", ""] {
            #expect(!QuickCommand.isGoodbye(t), "\(t)")
        }
    }

    @Test func okFattoFaProseguireENonChiude() {
        for t in ["ok fatto", "Fatto!", "Ok, fatto grazie", "ci sono", "ok", "va bene", "ho finito", "fatto, e adesso?", "MascaMagic ho fatto", "L'ho fatto"] {
            #expect(QuickCommand.isStepDone(t), "\(t)")
            #expect(!QuickCommand.isGoodbye(t), "\(t)")
            #expect(!QuickCommand.allowsClosing(t), "\(t)")
        }
        for t in ["ok grazie", "grazie MascaMagic", "ok chiudi", "MascaMagic", "", "non ho fatto", "apri Safari", "non ci sono riuscito"] {
            #expect(!QuickCommand.isStepDone(t), "\(t)")
        }
    }

    @Test func conUnPassoInCorsoServeUnCongedoEsplicito() {
        #expect(!QuickCommand.isGoodbye("ok grazie", waiting: true))
        #expect(QuickCommand.isThanks("ok grazie"))
        for t in ["ok chiudi", "grazie MascaMagic", "basta così"] {
            #expect(QuickCommand.isGoodbye(t, waiting: true), "\(t)")
        }
        #expect(QuickCommand.allowsClosing("va bene, ciao"))
        #expect(!QuickCommand.allowsClosing("scrivi a Mario"))
    }
}
