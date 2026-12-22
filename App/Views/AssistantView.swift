import MascaMagicCore
import SwiftUI

private let bubbleColor = Color(red: 58 / 255, green: 42 / 255, blue: 42 / 255)

/// Schermata «Chiedi al cappello»: un assistente che spiega i dubbi sul Mac un passo alla volta.
struct AssistantView: View {
    @Bindable var model: AppModel

    var body: some View {
        AssistantScreen(assistant: model.assistant) {
            // Uscendo dalla schermata il microfono si spegne sempre.
            model.assistant.closeVoiceSession()
            model.screen = .home
        }
    }
}

private struct AssistantScreen: View {
    @Environment(\.uiScale) private var u
    @Bindable var assistant: AssistantModel
    /// Il mouse è sopra il personaggio: ride e si agita.
    @State private var isTickled = false
    let goHome: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20 * u) {
            HStack(spacing: 18 * u) {
                BackButton(action: goHome)
                Text("Chiedi a MascaMagic").font(.system(size: 30 * u, weight: .bold))
                Spacer()
                if assistant.hasKey {
                    Button("Nuova domanda") { assistant.newConversation() }
                        .buttonStyle(BigButtonStyle(height: 52, fontSize: 18))
                        .disabled(assistant.isBusy)
                }
            }
            if assistant.hasKey {
                conversation
            } else {
                ActivationView(assistant: assistant)
            }
        }
        .padding(.horizontal, 44 * u)
        .padding(.vertical, 32 * u)
        .frame(maxWidth: 1600 * u, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
        .onAppear { assistant.refreshScreenPermission() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            assistant.refreshScreenPermission()
        }
    }

    // MARK: Conversazione

    private var conversation: some View {
        VStack(spacing: 18 * u) {
            HStack(alignment: .top, spacing: 28 * u) {
                hatColumn.frame(width: 320 * u)
                answerColumn
            }
            .frame(maxHeight: .infinity)
            inputRow
        }
    }

    private var hatColumn: some View {
        VStack(spacing: 14 * u) {
            HatView(mood: assistant.mood, isThinking: assistant.isBusy, isCrazy: isTickled)
                .frame(width: 240 * u, height: 240 * u)
                .onHover { isTickled = $0 }
            ScrollView {
                Text(assistant.say)
                    .font(.system(size: assistant.say.count > 110 ? 17 * u : 20 * u, weight: .bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: .infinity)
            Button { assistant.speaksAloud.toggle() } label: {
                BigLabel(assistant.speaksAloud ? "Leggi ad alta voce: sì" : "Leggi ad alta voce: no", systemImage: assistant.speaksAloud ? "speaker.wave.2" : "speaker.slash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BigButtonStyle(height: 52, fontSize: 17))
            .help("MascaMagic legge le risposte ad alta voce.")
            // Lo schermo è acceso in partenza e sta in piccolo: di solito non si tocca.
            HStack(spacing: 8 * u) {
                SmallToggle(
                    title: "Schermo", systemImage: "display", isOn: assistant.attachScreen,
                    problem: assistant.attachScreen && !assistant.screenAllowed ? "manca il permesso" : nil
                ) {
                    assistant.toggleScreen()
                }
                .help("Quando è acceso, a ogni domanda MascaMagic guarda cosa c'è sul tuo schermo, così capisce meglio. Le finestre di questa app non si vedono.")
            }
            .disabled(assistant.isBusy)
        }
    }

    private var answerColumn: some View {
        VStack(alignment: .leading, spacing: 14 * u) {
            // Il fumetto ha sempre lo stesso spazio, così il riquadro sotto non salta.
            HStack {
                Spacer(minLength: 60 * u)
                if let question = assistant.lastQuestion {
                    Text(question)
                        .font(.system(size: 22 * u, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .padding(.horizontal, 20 * u)
                        .padding(.vertical, 12 * u)
                        .background(RoundedRectangle(cornerRadius: 22 * u, style: .continuous).fill(bubbleColor))
                }
            }
            .frame(height: 76 * u, alignment: .trailing)
            card
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            Group {
                if assistant.isBusy {
                    VStack(spacing: 18 * u) {
                        ProgressView().controlSize(.large)
                        Text("Ci sto pensando…").font(.system(size: 26 * u, weight: .bold))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let step = assistant.currentStep {
                    stepContent(step)
                } else {
                    examples
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if !assistant.steps.isEmpty {
                buttonRow
                    .padding(.top, 14 * u)
            }
        }
        .padding(26 * u)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .card(cornerRadius: 22)
    }

    private func stepContent(_ step: AssistantStep) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14 * u) {
                Text("PASSO \(assistant.stepIndex + 1) DI \(assistant.steps.count)")
                    .font(.system(size: 16 * u, weight: .bold))
                    .foregroundStyle(Theme.coral)
                Text(step.text)
                    .font(.system(size: 28 * u, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if let detail = step.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 20 * u))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 14 * u) {
            Text("Prova a chiedere, per esempio:")
                .font(.system(size: 20 * u))
                .foregroundStyle(Theme.inkSoft)
            ForEach(
                ["Non trovo una foto che ho scaricato", "Come faccio a ingrandire le scritte?", "La stampante non stampa", "Come svuoto il cestino?"],
                id: \.self
            ) { example in
                Button {
                    assistant.question = example
                    assistant.ask()
                } label: {
                    Text(example).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(BigButtonStyle(height: 60, fontSize: 20))
            }
            Spacer(minLength: 0)
        }
    }

    /// Fila di tasti: l'altezza non cambia mai; solo l'azione del passo, se c'è, è il tasto principale.
    private var buttonRow: some View {
        let step = assistant.currentStep
        let isLast = assistant.stepIndex + 1 >= assistant.steps.count
        let hasAction = step?.action != nil
        return HStack(spacing: 14 * u) {
            if let step, let action = step.action {
                Button { assistant.perform(action) } label: { Text(step.actionLabel ?? "Aprilo per me") }
                    .buttonStyle(BigButtonStyle(kind: .primary, height: 52, fontSize: 18, minWidth: 200))
            }
            Button { assistant.nextStep() } label: { Text(isLast ? "Finito!" : "Fatto, e adesso?") }
                .buttonStyle(BigButtonStyle(kind: hasAction ? .secondary : .primary, height: 52, fontSize: 18, minWidth: 190))
            Spacer(minLength: 0)
            Button { assistant.notUnderstood() } label: { Text("Non ho capito") }
                .buttonStyle(BigButtonStyle(height: 52, fontSize: 18, minWidth: 160))
        }
        .disabled(assistant.isBusy)
    }

    private var inputRow: some View {
        HStack(spacing: 14 * u) {
            Button { assistant.toggleListening() } label: {
                BigLabel(assistant.voiceSession ? "Ti ascolto…" : "Parla", systemImage: assistant.voiceSession ? "waveform" : "mic.fill")
            }
            .buttonStyle(BigButtonStyle(height: 56, fontSize: 20, minWidth: 170))
            .overlay(
                RoundedRectangle(cornerRadius: 18 * u, style: .continuous)
                    .strokeBorder(Theme.coral, lineWidth: 3)
                    .opacity(assistant.voiceSession ? 1 : 0)
            )
            // Con l'ascolto acceso è sempre premibile: è il modo di spegnerlo.
            .disabled(assistant.isBusy && !assistant.voiceSession)
            .help(assistant.voiceSession ? "Premi per smettere di ascoltare. Puoi anche dire «grazie MascaMagic»." : "Premi e parla: ti ascolto finché non premi di nuovo.")
            TextField(assistant.voiceSession ? "Parla pure. Per smettere premi di nuovo il tasto" : "Scrivi qui la domanda, oppure premi Parla", text: $assistant.question)
                .textFieldStyle(.plain)
                .font(.system(size: 20 * u))
                .padding(.horizontal, 18 * u)
                .frame(height: 56 * u)
                .background(RoundedRectangle(cornerRadius: 18 * u, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 18 * u, style: .continuous).strokeBorder(Theme.lineStrong, lineWidth: 2))
                .onSubmit { assistant.ask() }
            Button { assistant.ask() } label: { Text("Chiedi") }
                .buttonStyle(BigButtonStyle(kind: .primary, height: 56, fontSize: 20, minWidth: 130))
                .disabled(!assistant.canAsk)
        }
    }
}

/// Interruttore piccolo e discreto: nome, e «sì» o «no».
private struct SmallToggle: View {
    @Environment(\.uiScale) private var u
    let title: String
    let systemImage: String
    let isOn: Bool
    /// Se c'è, si mostra al posto di «sì»: è acceso ma qualcosa gli impedisce di funzionare.
    var problem: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5 * u) {
                Image(systemName: systemImage)
                Text("\(title): \(problem ?? (isOn ? "sì" : "no"))")
            }
            .font(.system(size: 13 * u, weight: .medium))
            .foregroundStyle(problem == nil ? Theme.inkSoft : Theme.coral)
            .frame(maxWidth: .infinity, minHeight: 30 * u)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(problem ?? (isOn ? "acceso" : "spento"))")
    }
}

/// Attivazione: la chiave si incolla una volta sola e va nel Portachiavi.
private struct ActivationView: View {
    @Environment(\.uiScale) private var u
    @Bindable var assistant: AssistantModel
    @State private var keyText = ""

    var body: some View {
        VStack(spacing: 22 * u) {
            Spacer(minLength: 0)
            HatView(mood: .scusa)
                .frame(width: 200 * u, height: 200 * u)
            Text("MascaMagic va attivato una volta sola. Incolla qui la chiave e premi Attiva.")
                .font(.system(size: 22 * u, weight: .bold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: 640 * u)
            if let note = assistant.activationNote {
                Text(note)
                    .font(.system(size: 18 * u))
                    .foregroundStyle(Theme.coral)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 640 * u)
            }
            SecureField("Incolla qui la chiave", text: $keyText)
                .textFieldStyle(.plain)
                .font(.system(size: 20 * u))
                .padding(.horizontal, 18 * u)
                .frame(width: 560 * u, height: 56 * u)
                .background(RoundedRectangle(cornerRadius: 18 * u, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 18 * u, style: .continuous).strokeBorder(Theme.lineStrong, lineWidth: 2))
                .onSubmit(activate)
            Button("Attiva", action: activate)
                .buttonStyle(BigButtonStyle(kind: .primary, height: 56, fontSize: 20, minWidth: 180))
                .disabled(keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text("La chiave resta solo nel Portachiavi di questo Mac.")
                .font(.system(size: 16 * u))
                .foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func activate() {
        guard !keyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if assistant.saveKey(keyText) { keyText = "" }
    }
}
