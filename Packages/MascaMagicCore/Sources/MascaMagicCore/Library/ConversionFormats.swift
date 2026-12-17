import Foundation

/// Programmi Apple che sanno aprire un documento ed esportarlo in PDF su richiesta (AppleScript).
public enum IWorkApp: String, Sendable, CaseIterable, Equatable {
    case pages
    case numbers
    case keynote

    /// Nome che l'utente vede nel Launchpad.
    public var displayName: String {
        switch self {
        case .pages: "Pages"
        case .numbers: "Numbers"
        case .keynote: "Keynote"
        }
    }

    /// Identificativi dell'app: prima la versione del 2026 (Creator Studio), poi quella di sempre.
    public var bundleIdentifiers: [String] {
        switch self {
        case .pages: ["com.apple.Pages", "com.apple.iWork.Pages"]
        case .numbers: ["com.apple.Numbers", "com.apple.iWork.Numbers"]
        case .keynote: ["com.apple.Keynote", "com.apple.iWork.Keynote"]
        }
    }

    /// Nomi possibili dell'app in /Applications, se la ricerca per identificativo non trova nulla.
    public var applicationNames: [String] {
        ["\(displayName).app", "\(displayName) Creator Studio.app"]
    }

    /// Estensioni del formato proprio dell'app.
    public var nativeExtensions: Set<String> {
        switch self {
        case .pages: ["pages"]
        case .numbers: ["numbers"]
        case .keynote: ["key"]
        }
    }

    /// Estensioni di altri programmi che l'app sa aprire (Excel, PowerPoint, tabelle di testo).
    public var foreignExtensions: Set<String> {
        switch self {
        case .pages: []
        case .numbers: ["xlsx", "xls", "csv", "tsv"]
        case .keynote: ["pptx", "ppt", "ppsx", "pps"]
        }
    }

    /// Sorgente AppleScript che apre un documento e lo esporta in PDF.
    /// Argomenti dello script: percorso del documento, percorso del PDF, «1» se alla fine l'app va chiusa.
    /// L'esportazione si ritenta per qualche secondo: subito dopo l'apertura il documento può non essere pronto.
    public func exportScript(applicationPath: String) -> String {
        let escaped = applicationPath
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return """
        on run argv
            set sourceFile to POSIX file (item 1 of argv)
            set targetFile to POSIX file (item 2 of argv)
            set quitAfter to ((item 3 of argv) is "1")
            with timeout of 600 seconds
                tell application "\(escaped)"
                    set theDocument to open sourceFile
                    set attempts to 0
                    repeat
                        try
                            export theDocument to targetFile as PDF
                            exit repeat
                        on error errorMessage number errorNumber
                            set attempts to attempts + 1
                            if attempts > 20 then error errorMessage number errorNumber
                            delay 0.5
                        end try
                    end repeat
                    close theDocument saving no
                    if quitAfter then quit
                end tell
            end timeout
        end run
        """
    }
}

/// Come si porta un documento in PDF, deciso dall'estensione del file.
public enum ConversionRoute: Sendable, Equatable {
    /// Documento di testo che macOS legge da solo (Word, OpenOffice Writer, RTF, HTML, testo semplice).
    case text(plain: Bool)
    /// Documento da far aprire a Pages, Numbers o Keynote.
    case iWork(IWorkApp)
    /// Documento che solo LibreOffice (o OpenOffice) sa aprire.
    case libreOffice
}

public enum ConversionFormats {
    /// Testi con formattazione che `NSAttributedString` sa leggere.
    public static let richTextExtensions: Set<String> = [
        "docx", "doc", "odt", "rtf", "rtfd", "html", "htm", "webarchive",
    ]

    /// Testi da leggere così come sono (anche Markdown e LaTeX, che WordCraft sa salvare).
    public static let plainTextExtensions: Set<String> = ["txt", "text", "md", "markdown", "tex"]

    /// Formati di OpenOffice/LibreOffice e di vecchi programmi che solo LibreOffice converte.
    public static let libreOfficeExtensions: Set<String> = [
        "ods", "odp", "odg", "ott", "ots", "otp", "fodt", "fods", "fodp",
        "sxw", "sxc", "sxi", "wpd", "wps", "pub", "vsd", "vsdx",
    ]

    /// Tutte le estensioni di documento accettate oltre a foto e PDF, in ordine alfabetico.
    public static var documentExtensions: [String] {
        var all = richTextExtensions.union(plainTextExtensions).union(libreOfficeExtensions)
        for app in IWorkApp.allCases {
            all.formUnion(app.nativeExtensions)
            all.formUnion(app.foreignExtensions)
        }
        return all.sorted()
    }

    /// Strada per un file con questa estensione; `nil` se non è un documento che sappiamo convertire.
    public static func route(forExtension fileExtension: String) -> ConversionRoute? {
        let ext = fileExtension.lowercased()
        if richTextExtensions.contains(ext) { return .text(plain: false) }
        if plainTextExtensions.contains(ext) { return .text(plain: true) }
        for app in IWorkApp.allCases
        where app.nativeExtensions.contains(ext) || app.foreignExtensions.contains(ext) {
            return .iWork(app)
        }
        if libreOfficeExtensions.contains(ext) { return .libreOffice }
        return nil
    }

    /// Vero se, mancando l'app Apple, vale la pena provare con LibreOffice.
    public static func libreOfficeCanReplace(_ app: IWorkApp, forExtension fileExtension: String) -> Bool {
        app.foreignExtensions.contains(fileExtension.lowercased())
    }
}
