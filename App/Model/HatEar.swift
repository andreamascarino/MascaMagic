import AVFoundation
import Speech

/// Ascolto: trasforma in testo quello che la persona dice al microfono.
///
/// Usa il riconoscimento vocale di macOS in italiano (di norma con il servizio di Apple,
/// che capisce meglio di quello sul Mac). Si ferma da solo dopo una pausa, così non serve
/// premere altro: si preme «Parla», si fa la domanda e la domanda parte.
@MainActor
final class HatEar {
    enum Problem: Sendable {
        case microphoneDenied, speechDenied, unavailable, failed
    }

    /// Parole capite fin qui, mentre si parla.
    var onText: ((String) -> Void)?
    /// Fine dell'ascolto, con tutto il testo capito (anche vuoto).
    var onEnd: ((String) -> Void)?
    var onProblem: ((Problem) -> Void)?
    private(set) var isListening = false

    /// Pausa dopo cui la domanda si considera finita.
    private var pauseAfterSpeech = 1.8
    /// Attesa massima della prima parola.
    private var waitForFirstWord = 7.0
    /// Parole che aiutano il riconoscimento a capire i nomi che qui si usano spesso.
    private static let hints = [
        "MascaMagic", "Mac", "Mail", "Safari", "Finder", "Pages", "Numbers", "Anteprima", "Impostazioni",
        "PDF", "Wi-Fi", "scansione", "stampante", "scrivania", "cartella", "ok grazie",
    ]

    private let engine = AVAudioEngine()
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var heard = ""
    private var silenceTask: Task<Void, Never>?
    /// Cambia a ogni avvio e a ogni fine: le risposte in ritardo di un ascolto vecchio si scartano.
    private var session = 0

    /// `firstWordWait`: quanto aspettare la prima parola prima di smettere.
    /// `pause`: silenzio dopo cui la frase si considera finita (più corto per gli ordini in sequenza).
    func start(firstWordWait: Double = 7, pause: Double = 1.8) {
        waitForFirstWord = firstWordWait
        pauseAfterSpeech = pause
        guard !isListening else { return }
        isListening = true
        session += 1
        let current = session
        Task { [weak self] in
            let microphone = await Self.askMicrophone()
            let speech = microphone ? await Self.askSpeech() : false
            guard let self, self.isListening, self.session == current else { return }
            guard microphone else { self.fail(.microphoneDenied); return }
            guard speech else { self.fail(.speechDenied); return }
            self.begin()
        }
    }

    /// Ferma l'ascolto e consegna quello che è stato capito.
    func stop() {
        finish()
    }

    /// Ferma l'ascolto e butta via tutto.
    func cancel() {
        guard isListening else { return }
        teardown()
    }

    private func begin() {
        guard AVCaptureDevice.default(for: .audio) != nil,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "it-IT")),
              recognizer.isAvailable else {
            fail(.unavailable)
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.contextualStrings = Self.hints
        // Niente obbligo di riconoscimento sul Mac: quello del servizio di Apple capisce
        // l'italiano molto meglio (prova di Andrea, 17/12/2026); macOS sceglie il migliore.

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            fail(.unavailable)
            return
        }
        Self.installTap(on: input, format: format, request: request)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            fail(.failed)
            return
        }
        self.recognizer = recognizer
        self.request = request
        heard = ""
        let current = session
        task = Self.recognize(recognizer, request) { [weak self] text, isFinal, failed in
            Task { @MainActor in
                self?.received(text, isFinal: isFinal, failed: failed, session: current)
            }
        }
        armSilence(seconds: waitForFirstWord)
    }

    private func received(_ text: String, isFinal: Bool, failed: Bool, session: Int) {
        guard isListening, session == self.session else { return }
        if !text.isEmpty, text != heard {
            heard = text
            onText?(text)
            armSilence(seconds: pauseAfterSpeech)
        }
        if isFinal || failed { finish() }
    }

    private func finish() {
        guard isListening else { return }
        let text = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        teardown()
        onEnd?(text)
    }

    private func fail(_ problem: Problem) {
        teardown()
        onProblem?(problem)
    }

    private func teardown() {
        isListening = false
        session += 1
        silenceTask?.cancel()
        silenceTask = nil
        if engine.isRunning {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        recognizer = nil
    }

    private func armSilence(seconds: Double) {
        silenceTask?.cancel()
        silenceTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    // MARK: Fuori dal MainActor

    // Queste chiusure le chiama il sistema da altri thread: vanno create in un contesto non
    // isolato, altrimenti erediterebbero il MainActor e l'app si fermerebbe al primo richiamo.

    nonisolated private static func askMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    nonisolated private static func askSpeech() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    nonisolated private static func installTap(
        on node: AVAudioInputNode,
        format: AVAudioFormat,
        request: SFSpeechAudioBufferRecognitionRequest
    ) {
        // `append` si può chiamare dal thread dell'audio: è l'uso previsto dalla richiesta.
        nonisolated(unsafe) let sink = request
        node.removeTap(onBus: 0)
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            sink.append(buffer)
        }
    }

    nonisolated private static func recognize(
        _ recognizer: SFSpeechRecognizer,
        _ request: SFSpeechAudioBufferRecognitionRequest,
        handler: @escaping @Sendable (String, Bool, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString ?? ""
            handler(text, result?.isFinal ?? false, error != nil)
        }
    }
}
