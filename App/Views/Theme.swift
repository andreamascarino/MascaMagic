import SwiftUI

/// Colori e stili comuni: fondo chiaro, corallo dell'icona per le azioni principali, bersagli grandi.
enum Theme {
    /// Corallo scuro: testo bianco leggibile sopra (contrasto 5:1).
    static let coral = Color(red: 200 / 255, green: 55 / 255, blue: 47 / 255)
    static let coralTint = Color(red: 253 / 255, green: 232 / 255, blue: 227 / 255)
    static let ground = Color(red: 247 / 255, green: 246 / 255, blue: 244 / 255)
    static let panel = Color(red: 236 / 255, green: 234 / 255, blue: 231 / 255)
    static let line = Color(red: 226 / 255, green: 221 / 255, blue: 216 / 255)
    static let lineStrong = Color(red: 213 / 255, green: 207 / 255, blue: 201 / 255)
    static let ink = Color(red: 31 / 255, green: 27 / 255, blue: 26 / 255)
    static let inkSoft = Color(red: 92 / 255, green: 84 / 255, blue: 80 / 255)
    static let ok = Color(red: 46 / 255, green: 139 / 255, blue: 87 / 255)
}

private struct UIScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

extension EnvironmentValues {
    /// Quanto ingrandire testi, tasti e spazi rispetto alle misure di base: cresce con la finestra.
    /// Lo imposta `ContentView`; altrove (la finestrella sempre in vista) resta 1.
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
}

extension Theme {
    /// Le misure di base sono pensate per una finestra di 1180 × 800. A scatti del 5%, mai sotto 1.
    static func scale(for size: CGSize) -> CGFloat {
        let ratio = min(size.width / 1180, size.height / 800)
        return min(max((ratio * 20).rounded(.down) / 20, 1), 1.8)
    }
}

/// Tasto grande: pieno corallo per l'azione principale, bianco bordato per le altre.
struct BigButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary }
    var kind: Kind = .secondary
    var height: CGFloat = 52
    var fontSize: CGFloat = 18
    /// Larghezza minima: serve a tenere fermi i tasti quando cambia l'etichetta.
    var minWidth: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        BigButtonBody(configuration: configuration, kind: kind, height: height, fontSize: fontSize, minWidth: minWidth)
    }
}

private struct BigButtonBody: View {
    @Environment(\.uiScale) private var u
    let configuration: ButtonStyleConfiguration
    let kind: BigButtonStyle.Kind
    let height: CGFloat
    let fontSize: CGFloat
    let minWidth: CGFloat?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18 * u, style: .continuous)
        configuration.label
            .font(.system(size: fontSize * u, weight: .bold))
            .foregroundStyle(kind == .primary ? Color.white : Theme.ink)
            .lineLimit(1)
            .padding(.horizontal, 20 * u)
            .frame(minWidth: minWidth.map { $0 * u }, minHeight: height * u, maxHeight: height * u)
            .background(shape.fill(kind == .primary ? Theme.coral : Color.white))
            .overlay(shape.strokeBorder(kind == .primary ? Color.clear : Theme.lineStrong, lineWidth: 2))
            .contentShape(shape)
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
    }
}

/// Icona e testo affiancati per i tasti grandi.
struct BigLabel: View {
    @Environment(\.uiScale) private var u
    let title: String
    let systemImage: String

    init(_ title: String, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 8 * u) {
            Image(systemName: systemImage)
            Text(title)
        }
    }
}

/// Tasto «Inizio» per tornare alla schermata iniziale.
struct BackButton: View {
    @Environment(\.uiScale) private var u
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6 * u) {
                Image(systemName: "chevron.left")
                Text("Inizio")
            }
        }
        .buttonStyle(BigButtonStyle(height: 48, fontSize: 17))
        .keyboardShortcut(.cancelAction)
        .help("Torna alla schermata iniziale")
    }
}

extension View {
    /// Riquadro bianco con bordo, usato per raggruppare le opzioni.
    func card(cornerRadius: CGFloat = 18) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(shape.fill(Color.white))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Theme.line, lineWidth: 2))
    }
}
