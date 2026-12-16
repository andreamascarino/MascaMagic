import AppKit
import MascaMagicCore
import Observation
import UniformTypeIdentifiers

/// Stato della schermata Converti: scelta del documento, conversione, salvataggio o invio.
@MainActor
@Observable
final class ConvertModel {
    enum Mode: Sendable {
        /// Qualsiasi documento leggibile diventa un PDF.
        case toPDF
        /// Da un PDF si recupera il testo in un documento Word.
        case toWord
    }

    enum Phase: Equatable {
        case idle
        case working(String)
        /// Conversione pronta in un file provvisorio, in attesa di Salva o Salva e invia.
        case ready(URL)
        case saved(URL)
    }

    var mode: Mode = .toPDF {
        didSet { if mode != oldValue { reset() } }
    }

    private(set) var phase: Phase = .idle
    var errorMessage: String?
    var mailProblem: String?

    private let library: DocumentLibrary
    private let mailComposer = MailComposer()

    init(library: DocumentLibrary) {
        self.library = library
    }

    var isWorking: Bool {
        if case .working = phase { return true }
        return false
    }

    /// Torna allo stato iniziale, pronto per un altro documento.
    func reset() {
        guard !isWorking else { return }
        phase = .idle
    }

    /// Apre il pannello per scegliere il documento da convertire.
    func choose() {
        guard !isWorking else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        switch mode {
        case .toPDF:
            panel.title = "Scegli il documento da trasformare in PDF"
            panel.allowsMultipleSelection = true
            panel.allowedContentTypes = DocumentConverter.pdfSourceTypes
            panel.message = "Puoi scegliere più file insieme: diventano un solo PDF."
        case .toWord:
            panel.title = "Scegli il PDF da cui recuperare il testo"
            panel.allowsMultipleSelection = false
            panel.allowedContentTypes = [.pdf]
        }
        panel.prompt = "Converti"
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        convert(panel.urls)
    }

    /// Converte i file scelti o trascinati in un file provvisorio.
    func convert(_ sources: [URL]) {
        guard !isWorking, let first = sources.first else { return }
        let currentMode = mode
        let ext = currentMode == .toPDF ? "pdf" : "docx"
        let name = first.deletingPathExtension().lastPathComponent
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MascaMagic-conversioni", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = folder.appendingPathComponent("\(name).\(ext)")
        phase = .working(currentMode == .toPDF ? "Preparo il PDF…" : "Recupero il testo…")
        Task {
            do throws(ConversionError) {
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                } catch {
                    throw ConversionError.failed(error.localizedDescription)
                }
                switch currentMode {
                case .toPDF:
                    try await DocumentConverter.makePDF(from: sources, to: destination)
                case .toWord:
                    guard sources.count == 1, first.pathExtension.lowercased() == "pdf" else {
                        throw ConversionError.failed("per recuperare il testo serve un solo file PDF.")
                    }
                    try await DocumentConverter.makeWord(from: first, to: destination)
                }
                phase = .ready(destination)
            } catch {
                phase = .idle
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Salva il file pronto dove sceglie l'utente; con `thenMail` apre anche l'email con l'allegato.
    func save(thenMail: Bool) {
        guard case let .ready(temporary) = phase else { return }
        let panel = NSSavePanel()
        panel.title = thenMail ? "Salva e invia per email" : "Salva il documento"
        panel.prompt = thenMail ? "Salva e invia" : "Salva"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        if let type = UTType(filenameExtension: temporary.pathExtension) {
            panel.allowedContentTypes = [type]
        }
        panel.nameFieldStringValue = temporary.lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let manager = FileManager.default
            // Il pannello ha già chiesto conferma se il file esiste.
            if manager.fileExists(atPath: url.path) { try manager.removeItem(at: url) }
            try manager.copyItem(at: temporary, to: url)
            try? manager.removeItem(at: temporary.deletingLastPathComponent())
        } catch {
            errorMessage = "Non riesco a salvare il file: \(error.localizedDescription)"
            return
        }
        phase = .saved(url)
        Task { [library] in await library.register([url], origin: .conversion) }
        if thenMail {
            let subject = url.deletingPathExtension().lastPathComponent
            _ = mailComposer.compose(attachments: [url], subject: subject) { [weak self] message in
                self?.mailProblem = message
            }
        }
    }

    /// Mostra nel Finder il file appena salvato.
    func revealSaved() {
        guard case let .saved(url) = phase else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
