import Testing
import Foundation
@testable import MascaMagicCore

struct AssistantReplyParserTests {
    let pulito = #"""
    {"umore":"capito","frase":"Ecco!","passi":[
      {"testo":"Apri il Wi-Fi","dettaglio":"Si apre una finestra","azione":{"tipo":"impostazioni","valore":"wifi","etichetta":"Sì, aprila tu"}},
      {"testo":"Premi il tasto blu"}]}
    """#

    @Test func jsonPulito() {
        let r = AssistantReplyParser.parse(pulito)
        #expect(r.mood == .capito)
        #expect(r.say == "Ecco!")
        #expect(r.steps.count == 2)
        #expect(r.steps[0].id == 1)
        #expect(r.steps[1].id == 2)
        #expect(r.steps[0].action == .openSettings(pane: "wifi"))
        #expect(r.steps[0].actionLabel == "Sì, aprila tu")
        #expect(r.steps[0].detail == "Si apre una finestra")
        #expect(r.steps[1].action == nil)
    }

    @Test func jsonDentroBloccoCodice() {
        let r = AssistantReplyParser.parse("Ecco:\n```json\n\(pulito)\n```\nCiao")
        #expect(r.mood == .capito)
        #expect(r.steps.count == 2)
    }

    @Test func testoLiberoDiventaLaFrase() {
        let r = AssistantReplyParser.parse("  Ciao, non so cosa dire.  ")
        #expect(r.mood == .contento)
        #expect(r.say == "Ciao, non so cosa dire.")
        #expect(r.steps.isEmpty)
    }

    @Test func jsonRottoDiventaLaFrase() {
        let r = AssistantReplyParser.parse("{ non json }")
        #expect(r.say == "{ non json }")
        #expect(r.steps.isEmpty)
    }

    @Test func umoreIgnotoOMancanteDiventaContento() {
        #expect(AssistantReplyParser.parse(#"{"umore":"furioso","frase":"x"}"#).mood == .contento)
        #expect(AssistantReplyParser.parse(#"{"frase":"x"}"#).mood == .contento)
    }

    @Test func umoriPerIlModelloVengonoAccettati() {
        for umore in HatMood.perIlModello {
            let r = AssistantReplyParser.parse(#"{"umore":"\#(umore.rawValue)","frase":"x"}"#)
            #expect(r.mood == umore)
        }
        #expect(AssistantReplyParser.parse(#"{"umore":"Dubbio","frase":"x"}"#).mood == .dubbio)
    }

    @Test func umoriDecisiDallAppVengonoIgnorati() {
        for umore in [HatMood.ciao, .leggo, .attesa, .dormo, .ascolto, .parlo, .senzaRete, .guardo] {
            let r = AssistantReplyParser.parse(#"{"umore":"\#(umore.rawValue)","frase":"x"}"#)
            #expect(r.mood == .contento)
        }
    }

    @Test func occhialiSoloNeiVentiPrevisti() {
        let con: Set<HatMood> = [.leggo, .attesa, .parlo, .scusa, .sorpreso, .senzaRete, .attenzione]
        for umore in HatMood.allCases { #expect(umore.portaGliOcchiali == con.contains(umore)) }
        #expect(HatMood.allCases.count == 20)
    }

    @Test func passiSenzaTestoScartatiEIdProgressivi() {
        let r = AssistantReplyParser.parse(#"{"frase":"x","passi":[{"dettaglio":"no"},{"testo":"uno"},{"testo":""},{"testo":"due"}]}"#)
        #expect(r.steps.map(\.text) == ["uno", "due"])
        #expect(r.steps.map(\.id) == [1, 2])
    }

    @Test func azioniValideConEtichettaPredefinita() {
        let r = AssistantReplyParser.parse(#"""
        {"frase":"x","passi":[
         {"testo":"a","azione":{"tipo":"app","valore":"Safari"}},
         {"testo":"b","azione":{"tipo":"cartella","valore":"download"}},
         {"testo":"c","azione":{"tipo":"pagina","valore":"https://support.apple.com/it-it/guide/mac-help"}}]}
        """#)
        #expect(r.steps[0].action == .openApp(name: "Safari"))
        #expect(r.steps[0].actionLabel == "Sì, aprilo tu")
        #expect(r.steps[1].action == .openFolder(.download))
        #expect(r.steps[2].action == .openWebPage(URL(string: "https://support.apple.com/it-it/guide/mac-help")!))
    }

    @Test func azioneCheApreUnaSchermataDiMascaMagic() {
        let r = AssistantReplyParser.parse(#"""
        {"umore":"magia","frase":"Ci penso io!","passi":[
         {"testo":"Apro la scansione","azione":{"tipo":"mascamagic","valore":"Scansione","etichetta":"Sì, apri la scansione"}},
         {"testo":"b","azione":{"tipo":"mascamagic","valore":"converti"}},
         {"testo":"c","azione":{"tipo":"mascamagic","valore":"cerca"}}]}
        """#)
        #expect(r.steps[0].action == .openFeature(.scansione))
        #expect(r.steps[0].actionLabel == "Sì, apri la scansione")
        #expect(r.steps[1].action == .openFeature(.converti))
        #expect(r.steps[2].action == .openFeature(.cerca))
    }

    @Test func ilPromptDiceCosaFaMascaMagicDaSolo() {
        let testo = AssistantPrompt.system(facts: MacFacts(facts: []))
        #expect(testo.contains("tipo \"mascamagic\""))
        for funzione in AssistantFeature.allCases { #expect(testo.contains(funzione.rawValue)) }
    }

    @Test func azioniDellaModalitaAVoce() {
        let r = AssistantReplyParser.parse(#"""
        {"frase":"Ecco!","passi":[
         {"testo":"mail","azione":{"tipo":"posta","oggetto":"Saluti","testo":"Ciao!\nA presto"}},
         {"testo":"scrivo","azione":{"tipo":"scrivi","valore":" ciao ","dove":"testo"}},
         {"testo":"scrivo","azione":{"tipo":"scrivi","valore":"ciao"}},
         {"testo":"tasto","azione":{"tipo":"tasto","valore":"Seleziona Tutto"}},
         {"testo":"no","azione":{"tipo":"tasto","valore":"f13"}},
         {"testo":"no","azione":{"tipo":"scrivi","valore":""}}]}
        """#)
        #expect(r.steps[0].action == .newMail(to: "", subject: "Saluti", body: "Ciao!\nA presto"))
        #expect(r.steps[1].action == .typeText(" ciao ", inMainText: true))
        #expect(r.steps[2].action == .typeText("ciao", inMainText: false))
        #expect(r.steps[3].action == .pressKey(.selezionatutto))
        #expect(r.steps[4].action == nil)
        #expect(r.steps[5].action == nil)
        #expect(r.steps[1].action?.controlsOtherApps == true)
        #expect(r.steps[0].action?.controlsOtherApps == false)
        #expect(r.done == false)
    }

    @Test func clicConNomeEPuntoEProseguimento() {
        let r = AssistantReplyParser.parse(#"""
        {"frase":"Apro il menu.","continua":true,"passi":[
         {"testo":"a","azione":{"tipo":"clic","nome":"File","x":52,"y":11}},
         {"testo":"b","azione":{"tipo":"clic","nome":"Allega"}},
         {"testo":"c","azione":{"tipo":"clic","x":500,"y":500,"doppio":true}},
         {"testo":"d","azione":{"tipo":"clic","nome":"Stampa","x":1500,"y":20}},
         {"testo":"e","azione":{"tipo":"clic","x":10}}]}
        """#)
        #expect(r.continues)
        #expect(r.steps[0].action == .click(name: "File", x: 52, y: 11, double: false))
        #expect(r.steps[1].action == .click(name: "Allega", x: nil, y: nil, double: false))
        #expect(r.steps[2].action == .click(name: "", x: 500, y: 500, double: true))
        #expect(r.steps[3].action == .click(name: "Stampa", x: nil, y: nil, double: false))
        #expect(r.steps[4].action == nil)
        #expect(r.steps[0].action?.controlsOtherApps == true)
    }

    @Test func leCoseDelicateVoglionoLaRichiestaDellaPersona() {
        #expect(AssistantReply.servePermesso(perPremere: "Invia", richiesta: "scrivi ciao a Mario"))
        #expect(!AssistantReply.servePermesso(perPremere: "Invia", richiesta: "ok invia pure"))
        #expect(AssistantReply.servePermesso(perPremere: "Elimina messaggio", richiesta: "apri la posta"))
        #expect(!AssistantReply.servePermesso(perPremere: "Allega", richiesta: "apri la posta"))
    }

    @Test func rispostaVuotaEFineDellaModalitaAVoce() {
        let vuota = AssistantReplyParser.parse(#"{"frase":"","passi":[]}"#)
        #expect(vuota.say.isEmpty)
        #expect(vuota.steps.isEmpty)
        #expect(vuota.done == false)
        let fine = AssistantReplyParser.parse(#"{"umore":"grazie","frase":"Prego!","passi":[],"fine":true}"#)
        #expect(fine.done)
        #expect(fine.say == "Prego!")
        #expect(fine.mood == .grazie)
    }

    @Test func azioniNonValideDiventanoNil() {
        let r = AssistantReplyParser.parse(#"""
        {"frase":"x","passi":[
         {"testo":"a","azione":{"tipo":"impostazioni","valore":"inesistente"}},
         {"testo":"b","azione":{"tipo":"cartella","valore":"cestino"}},
         {"testo":"c","azione":{"tipo":"pagina","valore":"http://support.apple.com"}},
         {"testo":"e","azione":{"tipo":"mascamagic","valore":"stampa"}},
         {"testo":"d","azione":{"tipo":"boh","valore":"x"}}]}
        """#)
        #expect(r.steps.count == 5)
        #expect(r.steps.allSatisfy { $0.action == nil && $0.actionLabel == nil })
    }

    @Test func pannelliImpostazioniCompleti() {
        #expect(AssistantSettingsPanes.urls.count == 22)
        #expect(AssistantSettingsPanes.url(for: "wifi")?.absoluteString == "x-apple.systempreferences:com.apple.wifi-settings-extension")
        #expect(AssistantSettingsPanes.url(for: "xx") == nil)
    }
}
