import Foundation
import Testing
@testable import MascaMagicCore

@Suite("Formati convertibili in PDF")
struct ConversionFormatsTests {
    @Test("Word, OpenOffice Writer e RTF si leggono come testo formattato")
    func testiFormattati() {
        for ext in ["docx", "DOC", "odt", "rtf", "html"] {
            #expect(ConversionFormats.route(forExtension: ext) == .text(plain: false))
        }
    }

    @Test("Testo semplice, Markdown e LaTeX si leggono così come sono")
    func testiSemplici() {
        for ext in ["txt", "md", "tex"] {
            #expect(ConversionFormats.route(forExtension: ext) == .text(plain: true))
        }
    }

    @Test("Pages, Numbers e Keynote aprono i propri documenti e quelli di Office")
    func documentiApple() {
        #expect(ConversionFormats.route(forExtension: "pages") == .iWork(.pages))
        #expect(ConversionFormats.route(forExtension: "Numbers") == .iWork(.numbers))
        #expect(ConversionFormats.route(forExtension: "xlsx") == .iWork(.numbers))
        #expect(ConversionFormats.route(forExtension: "csv") == .iWork(.numbers))
        #expect(ConversionFormats.route(forExtension: "key") == .iWork(.keynote))
        #expect(ConversionFormats.route(forExtension: "pptx") == .iWork(.keynote))
    }

    @Test("Fogli e presentazioni di OpenOffice passano da LibreOffice")
    func documentiOpenOffice() {
        for ext in ["ods", "odp", "odg"] {
            #expect(ConversionFormats.route(forExtension: ext) == .libreOffice)
        }
    }

    @Test("Un'estensione sconosciuta non ha una strada")
    func sconosciuta() {
        #expect(ConversionFormats.route(forExtension: "zip") == nil)
        #expect(ConversionFormats.route(forExtension: "") == nil)
    }

    @Test("LibreOffice sostituisce l'app Apple solo per i formati di Office")
    func ripiegoLibreOffice() {
        #expect(ConversionFormats.libreOfficeCanReplace(.numbers, forExtension: "XLSX"))
        #expect(ConversionFormats.libreOfficeCanReplace(.keynote, forExtension: "pptx"))
        #expect(!ConversionFormats.libreOfficeCanReplace(.pages, forExtension: "pages"))
        #expect(!ConversionFormats.libreOfficeCanReplace(.numbers, forExtension: "numbers"))
    }

    @Test("Ogni estensione dell'elenco ha una strada e nessuna è doppia")
    func elencoCoerente() {
        let all = ConversionFormats.documentExtensions
        #expect(Set(all).count == all.count)
        for ext in all {
            #expect(ConversionFormats.route(forExtension: ext) != nil)
        }
        #expect(all.contains("pages"))
        #expect(all.contains("odt"))
    }

    @Test("Lo script di esportazione nomina l'app per percorso e protegge i caratteri speciali")
    func scriptEsportazione() {
        let script = IWorkApp.pages.exportScript(applicationPath: "/Applications/Pages \"nuova\".app")
        #expect(script.contains("tell application \"/Applications/Pages \\\"nuova\\\".app\""))
        #expect(script.contains("export theDocument to targetFile as PDF"))
        #expect(script.contains("close theDocument saving no"))
        #expect(script.contains("POSIX file (item 1 of argv)"))
    }

    @Test("Si cerca prima l'app del 2026, poi quella di sempre")
    func identificativi() {
        #expect(IWorkApp.pages.bundleIdentifiers == ["com.apple.Pages", "com.apple.iWork.Pages"])
        #expect(IWorkApp.keynote.applicationNames.contains("Keynote Creator Studio.app"))
    }
}
