import Foundation

/// «Copia personale»: un DMG creato su questo Mac con dentro la chiave del cappello,
/// da portare su un altro Mac (chiavetta USB) senza passare da Internet.
///
/// La chiave finisce in un file dentro l'app copiata; al primo avvio sull'altro Mac
/// l'app la sposta nel Portachiavi e non chiede nulla. Il DMG pubblico non la contiene mai.
enum PersonalCopy {
    private static let resourceName = "chiave-cappello"
    private static let resourceExtension = "txt"

    /// Chiave trovata dentro l'app (solo nelle copie personali).
    static func embeddedKey() -> String? {
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: resourceExtension),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Crea il DMG. Restituisce `nil` se è andato tutto bene, altrimenti il messaggio d'errore.
    static func build(key: String, to destination: URL) async -> String? {
        let source = Bundle.main.bundleURL
        return await Task.detached(priority: .userInitiated) { () -> String? in
            let files = FileManager.default
            let work = files.temporaryDirectory.appendingPathComponent("MascaMagic-copia-\(UUID().uuidString)")
            let stage = work.appendingPathComponent("MascaMagic")
            let app = stage.appendingPathComponent("MascaMagic.app")
            let image = work.appendingPathComponent("MascaMagic-personale.dmg")
            // La cartella di lavoro contiene la chiave: va tolta comunque vada.
            defer { try? files.removeItem(at: work) }
            do {
                try files.createDirectory(at: stage, withIntermediateDirectories: true)
            } catch {
                return "Non riesco a preparare la cartella di lavoro."
            }
            guard run("/usr/bin/ditto", [source.path, app.path]) else {
                return "Non riesco a copiare l'app."
            }
            let keyFile = app.appendingPathComponent("Contents/Resources/\(resourceName).\(resourceExtension)")
            do {
                try key.write(to: keyFile, atomically: true, encoding: .utf8)
            } catch {
                return "Non riesco a scrivere la chiave nella copia."
            }
            // Senza il marchio di quarantena l'altro Mac apre l'app con un doppio clic.
            _ = run("/usr/bin/xattr", ["-cr", app.path])
            guard run("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", app.path]) else {
                return "Non riesco a firmare la copia."
            }
            try? files.createSymbolicLink(
                atPath: stage.appendingPathComponent("Applications").path,
                withDestinationPath: "/Applications"
            )
            guard run("/usr/bin/hdiutil", [
                "create", "-volname", "MascaMagic", "-srcfolder", stage.path,
                "-ov", "-format", "UDZO", image.path,
            ]) else {
                return "Non riesco a creare il DMG."
            }
            do {
                if files.fileExists(atPath: destination.path) {
                    try files.removeItem(at: destination)
                }
                try files.moveItem(at: image, to: destination)
            } catch {
                return "Non riesco a salvare il DMG dove hai scelto."
            }
            return nil
        }.value
    }

    /// Avvia un programma di sistema e dice se è finito bene.
    private static func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
