import AppKit
import MascaMagicCore

/// Conversioni in PDF affidate ad altri programmi del Mac: Pages, Numbers e Keynote (AppleScript)
/// e LibreOffice/OpenOffice (riga di comando). Niente di tutto questo è incluso nell'app:
/// se il programma manca, l'errore dice quale serve.
enum ExternalConverter {
    // MARK: Pages, Numbers, Keynote

    /// Fa aprire il documento all'app Apple giusta e glielo fa esportare in PDF.
    /// Se l'app manca o non ci riesce, prova LibreOffice (solo formati di Office) e poi
    /// l'anteprima PDF che i documenti Apple a volte portano con sé.
    static func exportWithIWork(
        _ app: IWorkApp, source: URL, to destination: URL
    ) async throws(ConversionError) {
        let name = source.lastPathComponent
        let fileExtension = source.pathExtension.lowercased()
        var denied = false

        if let found = await locate(app) {
            let script = app.exportScript(applicationPath: found.url.path)
            let result = await run(
                URL(fileURLWithPath: "/usr/bin/osascript"),
                ["-e", script, source.path, destination.path, found.wasRunning ? "0" : "1"],
                timeout: 660
            )
            if let result, result.status == 0, exists(destination) { return }
            // -1743: l'utente non ha concesso (o ha negato) il permesso di automazione.
            denied = result?.output.contains("-1743") == true
            try? FileManager.default.removeItem(at: destination)
        }

        if ConversionFormats.libreOfficeCanReplace(app, forExtension: fileExtension),
           let office = await locateLibreOffice() {
            try await convert(with: office, source: source, to: destination)
            return
        }
        if app.nativeExtensions.contains(fileExtension),
           await copyEmbeddedPreview(of: source, to: destination) {
            return
        }
        if denied { throw ConversionError.automationDenied(app: app.displayName) }
        if await locate(app) == nil {
            throw ConversionError.needsApp(file: name, app: app.displayName)
        }
        throw ConversionError.failed("\(app.displayName) non è riuscito a esportare «\(name)» in PDF.")
    }

    private struct LocatedApp: Sendable {
        let url: URL
        let wasRunning: Bool
    }

    /// Cerca l'app per identificativo (versione del 2026 e precedente), poi per nome in /Applications.
    @MainActor
    private static func locate(_ app: IWorkApp) -> LocatedApp? {
        for identifier in app.bundleIdentifiers {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) {
                let running = !NSRunningApplication.runningApplications(withBundleIdentifier: identifier).isEmpty
                return LocatedApp(url: url, wasRunning: running)
            }
        }
        for applicationName in app.applicationNames {
            let url = URL(fileURLWithPath: "/Applications").appendingPathComponent(applicationName)
            if FileManager.default.fileExists(atPath: url.path) {
                let running = NSWorkspace.shared.runningApplications.contains { $0.bundleURL == url }
                return LocatedApp(url: url, wasRunning: running)
            }
        }
        return nil
    }

    /// I documenti Apple sono cartelle o archivi zip; quelli vecchi contengono `QuickLook/Preview.pdf`.
    private static func copyEmbeddedPreview(of source: URL, to destination: URL) async -> Bool {
        let manager = FileManager.default
        let inside = source.appendingPathComponent("QuickLook/Preview.pdf")
        if manager.fileExists(atPath: inside.path) {
            return (try? manager.copyItem(at: inside, to: destination)) != nil
        }
        let folder = destination.deletingLastPathComponent()
            .appendingPathComponent("anteprima-\(UUID().uuidString)", isDirectory: true)
        defer { try? manager.removeItem(at: folder) }
        let result = await run(
            URL(fileURLWithPath: "/usr/bin/unzip"),
            ["-o", "-j", "-qq", source.path, "QuickLook/Preview.pdf", "-d", folder.path],
            timeout: 60
        )
        let extracted = folder.appendingPathComponent("Preview.pdf")
        guard result?.status == 0, manager.fileExists(atPath: extracted.path) else { return false }
        return (try? manager.copyItem(at: extracted, to: destination)) != nil
    }

    // MARK: LibreOffice e OpenOffice

    /// Converte con LibreOffice (o OpenOffice) senza mostrarne le finestre.
    static func convertWithLibreOffice(source: URL, to destination: URL) async throws(ConversionError) {
        guard let office = await locateLibreOffice() else {
            throw ConversionError.needsLibreOffice(file: source.lastPathComponent)
        }
        try await convert(with: office, source: source, to: destination)
    }

    /// Percorso dell'eseguibile `soffice`, se LibreOffice o OpenOffice sono installati.
    @MainActor
    private static func locateLibreOffice() -> URL? {
        var candidates: [URL] = []
        for identifier in ["org.libreoffice.script", "org.openoffice.script"] {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) {
                candidates.append(url)
            }
        }
        candidates.append(URL(fileURLWithPath: "/Applications/LibreOffice.app"))
        candidates.append(URL(fileURLWithPath: "/Applications/OpenOffice.app"))
        for application in candidates {
            let executable = application.appendingPathComponent("Contents/MacOS/soffice")
            if FileManager.default.isExecutableFile(atPath: executable.path) { return executable }
        }
        return nil
    }

    private static func convert(
        with office: URL, source: URL, to destination: URL
    ) async throws(ConversionError) {
        let manager = FileManager.default
        let folder = destination.deletingLastPathComponent()
            .appendingPathComponent("ufficio-\(UUID().uuidString)", isDirectory: true)
        defer { try? manager.removeItem(at: folder) }
        // Profilo separato: così la conversione funziona anche con LibreOffice già aperto.
        let profile = folder.appendingPathComponent("profilo", isDirectory: true)
        let result = await run(
            office,
            [
                "-env:UserInstallation=\(profile.absoluteString)",
                "--headless", "--convert-to", "pdf", "--outdir", folder.path, source.path,
            ],
            timeout: 300
        )
        let produced = folder
            .appendingPathComponent(source.deletingPathExtension().lastPathComponent)
            .appendingPathExtension("pdf")
        guard result?.status == 0, manager.fileExists(atPath: produced.path),
              (try? manager.moveItem(at: produced, to: destination)) != nil else {
            throw ConversionError.failed(
                "LibreOffice non è riuscito a convertire «\(source.lastPathComponent)»."
            )
        }
    }

    // MARK: Programmi esterni

    private struct ToolResult: Sendable {
        let status: Int32
        let output: String
    }

    private static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// Avvia un programma e ne aspetta la fine senza bloccare l'interfaccia.
    /// Oltre il tempo massimo il programma viene fermato. `nil` se non parte.
    private static func run(_ executable: URL, _ arguments: [String], timeout: TimeInterval) async -> ToolResult? {
        await Task.detached(priority: .userInitiated) { () -> ToolResult? in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            process.standardInput = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                return nil
            }
            let identifier = process.processIdentifier
            let stopper = DispatchWorkItem { kill(identifier, SIGTERM) }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: stopper)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            stopper.cancel()
            return ToolResult(
                status: process.terminationStatus,
                output: String(decoding: data, as: UTF8.self)
            )
        }.value
    }
}
