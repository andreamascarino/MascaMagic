import AVFoundation
import Foundation

/// La voce propria di MascaMagic: un bambino mago allegro, inclusa nell'app.
///
/// Il motore è un programma a parte (`mascamagic-voce`, cioè `sherpa-onnx-offline-tts` con il
/// modello libero Kokoro) che sta in `Contents/Resources/Voce` e viene avviato per ogni frase:
/// scrive un file audio che l'app poi riproduce. La voce scelta da Andrea («Maschietto C») è
/// una miscela preparata alla costruzione del DMG (`Strumenti/voce/prepara_voce.py`); qui si
/// aggiungono il tono più alto e il passo svelto. Se la cartella non c'è (build senza voce)
/// o il motore fallisce, `HatVoice` ripiega sulla voce del Mac.
@MainActor
final class BundledVoice {
    /// Di quanto si alza il tono: 3 semitoni.
    nonisolated private static let pitch = 1.189207
    /// Velocità finale del parlato rispetto al naturale.
    nonisolated private static let tempo = 1.15

    private struct Files: Sendable {
        let helper: URL
        let model: URL
        let voices: URL
        let tokens: URL
        let data: URL
    }

    private static let files: Files? = {
        guard let folder = Bundle.main.resourceURL?.appendingPathComponent("Voce", isDirectory: true) else { return nil }
        let files = Files(
            helper: folder.appendingPathComponent("mascamagic-voce"),
            model: folder.appendingPathComponent("model.onnx"),
            voices: folder.appendingPathComponent("voce-mascamagic.bin"),
            tokens: folder.appendingPathComponent("tokens.txt"),
            data: folder.appendingPathComponent("espeak-ng-data", isDirectory: true)
        )
        let manager = FileManager.default
        let all = [files.helper, files.model, files.voices, files.tokens, files.data]
        return all.allSatisfy { manager.fileExists(atPath: $0.path) } ? files : nil
    }()

    /// Vero se l'app contiene la voce e finora ha funzionato.
    static var isAvailable: Bool { files != nil && !broken }
    private static var broken = false

    /// Chiamata quando tutto il testo è stato letto (non quando lo si interrompe).
    var onFinish: (@MainActor () -> Void)?
    /// Chiamata se il motore non riesce: riceve il testo ancora da leggere.
    var onFailure: (@MainActor (String) -> Void)?

    /// Cambia a ogni nuova lettura o interruzione: i lavori vecchi si riconoscono e si scartano.
    private var turn = 0
    private var clips: [URL] = []
    private var synthesisDone = true
    private var player: AVAudioPlayer?
    private var playerDelegate: ClipDelegate?

    /// Legge in anticipo il modello dal disco, così quando arriva la risposta il motore parte
    /// subito. Si chiama mentre si aspetta la risposta alla domanda.
    static func warmUp() {
        guard let files = files, !broken else { return }
        let model = files.model
        Task.detached(priority: .utility) {
            guard let handle = try? FileHandle(forReadingFrom: model) else { return }
            defer { try? handle.close() }
            while let chunk = try? handle.read(upToCount: 8 << 20), !chunk.isEmpty {}
        }
    }

    /// Restituisce vero se la lettura è partita.
    @discardableResult
    func speak(_ text: String) -> Bool {
        guard let files = Self.files, !Self.broken else { return false }
        let sentences = Self.sentences(of: text)
        guard !sentences.isEmpty else { return false }
        stop()
        let mine = turn
        synthesisDone = false
        Task { [weak self] in
            for (index, sentence) in sentences.enumerated() {
                guard let self, self.turn == mine else { return }
                let clip = await Self.synthesize(sentence, files: files)
                guard self.turn == mine else {
                    if let clip { try? FileManager.default.removeItem(at: clip) }
                    return
                }
                guard let clip else {
                    // Il motore non ha funzionato: da qui in poi legge la voce del Mac.
                    Self.broken = true
                    self.synthesisDone = true
                    self.turn += 1
                    self.onFailure?(sentences[index...].joined(separator: " "))
                    return
                }
                self.clips.append(clip)
                if self.player == nil { self.playNext() }
            }
            guard let self, self.turn == mine else { return }
            self.synthesisDone = true
            if self.player == nil, self.clips.isEmpty { self.onFinish?() }
        }
        return true
    }

    func stop() {
        turn += 1
        synthesisDone = true
        player?.stop()
        player = nil
        playerDelegate = nil
        for clip in clips { try? FileManager.default.removeItem(at: clip) }
        clips = []
    }

    private func playNext() {
        guard !clips.isEmpty else {
            if synthesisDone { onFinish?() }
            return
        }
        let clip = clips.removeFirst()
        let mine = turn
        guard let next = try? AVAudioPlayer(contentsOf: clip) else {
            try? FileManager.default.removeItem(at: clip)
            playNext()
            return
        }
        let delegate = ClipDelegate { [weak self] in
            Task { @MainActor in
                try? FileManager.default.removeItem(at: clip)
                guard let self, self.turn == mine else { return }
                self.player = nil
                self.playerDelegate = nil
                self.playNext()
            }
        }
        next.delegate = delegate
        player = next
        playerDelegate = delegate
        next.play()
    }

    // MARK: Frasi

    /// Divide il testo in frasi, così la prima parte si sente subito mentre il resto si prepara.
    /// Il primo pezzo è corto apposta (si ferma anche a una virgola): è quello che fa aspettare.
    nonisolated static func sentences(of text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        for character in text.replacingOccurrences(of: "\n", with: " ") {
            current.append(character)
            let isFirst = pieces.isEmpty
            let ends = isFirst ? ".!?:;,".contains(character) : ".!?".contains(character)
            if ends, current.count >= (isFirst ? 12 : 40) {
                pieces.append(current)
                current = ""
            }
        }
        pieces.append(current)
        return pieces
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { String($0.drop { $0 == "-" || $0 == "–" || $0 == "—" || $0 == " " }) }
            .filter { piece in piece.contains { $0.isLetter || $0.isNumber } }
    }

    // MARK: Motore

    /// Fa leggere una frase al motore e restituisce il file audio pronto, o `nil` se fallisce.
    nonisolated private static func synthesize(_ sentence: String, files: Files) async -> URL? {
        await Task.detached(priority: .userInitiated) { () -> URL? in
            let output = FileManager.default.temporaryDirectory
                .appendingPathComponent("mascamagic-voce-\(UUID().uuidString).wav")
            let threads = min(max(ProcessInfo.processInfo.activeProcessorCount - 2, 2), 8)
            // Il motore parla un po' più piano di quanto serve: alzando il tono accelera anche.
            let lengthScale = pitch / tempo
            let process = Process()
            process.executableURL = files.helper
            process.arguments = [
                "--kokoro-model=\(files.model.path)",
                "--kokoro-voices=\(files.voices.path)",
                "--kokoro-tokens=\(files.tokens.path)",
                "--kokoro-data-dir=\(files.data.path)",
                "--kokoro-lang=it",
                "--kokoro-length-scale=\(String(format: "%.3f", lengthScale))",
                "--num-threads=\(threads)",
                "--output-filename=\(output.path)",
                sentence,
            ]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                return nil
            }
            let identifier = process.processIdentifier
            let stopper = DispatchWorkItem { kill(identifier, SIGTERM) }
            DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: stopper)
            process.waitUntilExit()
            stopper.cancel()
            guard process.terminationStatus == 0, raisePitch(of: output) else {
                try? FileManager.default.removeItem(at: output)
                return nil
            }
            return output
        }.value
    }

    /// Alza il tono dichiarando nel file una frequenza di campionamento più alta:
    /// stessi campioni, letti più in fretta. Restituisce falso se il file non è un WAV valido.
    nonisolated private static func raisePitch(of url: URL) -> Bool {
        guard var data = try? Data(contentsOf: url), data.count > 44,
              data.prefix(4) == Data("RIFF".utf8),
              data.subdata(in: 8..<16) == Data("WAVEfmt ".utf8) else { return false }
        func read(_ offset: Int) -> UInt32 {
            UInt32(data[offset]) | UInt32(data[offset + 1]) << 8 | UInt32(data[offset + 2]) << 16 | UInt32(data[offset + 3]) << 24
        }
        func write(_ value: UInt32, _ offset: Int) {
            for index in 0..<4 { data[offset + index] = UInt8((value >> (8 * UInt32(index))) & 0xFF) }
        }
        let rate = read(24)
        let byteRate = read(28)
        guard rate > 0, byteRate % rate == 0 else { return false }
        let newRate = UInt32((Double(rate) * pitch).rounded())
        write(newRate, 24)
        write(newRate * (byteRate / rate), 28)
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}

private final class ClipDelegate: NSObject, AVAudioPlayerDelegate, @unchecked Sendable {
    let finished: @Sendable () -> Void

    init(finished: @escaping @Sendable () -> Void) {
        self.finished = finished
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        finished()
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        finished()
    }
}
