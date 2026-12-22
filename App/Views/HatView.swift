import MascaMagicCore
import SwiftUI

/// Il cappello disegnato con forme SwiftUI su una griglia 1024×1024.
struct HatView: View {
    let mood: HatMood
    var isThinking: Bool = false
    /// Quando ci si passa sopra con il mouse: ride e si agita come un matto.
    var isCrazy: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Il TimelineView gira solo quando serve: pensiero, attesa (C che girano), sonno (respiro).
        let mood = isCrazy ? HatMood.ridere : self.mood
        let crazy = isCrazy && !reduceMotion
        let animated = (isThinking || crazy || mood == .attesa || mood == .dormo) && !reduceMotion
        let jumpHeight: CGFloat = mood == .fatto ? 0.12 : 0.05
        // Con «riduci movimento» il valore che fa partire il saltello non cambia mai.
        let trigger = reduceMotion ? 0 : (HatMood.allCases.firstIndex(of: mood) ?? 0)
        // Occhiali sugli occhi (0) o appoggiati sulla tesa: la differenza scivola in circa 0,35 s.
        let glassesLift: Double = mood.portaGliOcchiali ? 0 : Double(HatFaces.restingLift)
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let tilt = crazy ? sin(t * 17) * 13 + sin(t * 7.3) * 6 : (animated && isThinking ? sin(t * 2.2) * 4 : 0)
                let wobble = crazy ? 1 + 0.07 * sin(t * 23) : 1
                let hopX = crazy ? sin(t * 13) * 0.045 * side : 0
                let hopY = crazy ? -abs(sin(t * 11)) * 0.08 * side : 0
                let pulse = crazy ? 1 + 0.3 * sin(t * 15) : (animated && isThinking ? 1 + 0.18 * sin(t * 4.5) : 1)
                let spin = animated && mood == .attesa ? (t * 220).truncatingRemainder(dividingBy: 360) : 0
                let breath = animated && mood == .dormo ? 1 + 0.02 * sin(t * 1.6) : 1
                HatDrawing(
                    mood: mood,
                    paperRise: mood == .capito ? 50 : 0,
                    glassesLift: glassesLift,
                    pulse: pulse,
                    spin: spin
                )
                .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.35), value: mood)
                .scaleEffect(x: 1, y: breath, anchor: .bottom)
                .rotationEffect(.degrees(tilt))
                .scaleEffect(wobble)
                .offset(x: hopX, y: hopY)
            }
            .frame(width: side, height: side)
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { content, value in
                content.offset(y: -value * side)
            } keyframes: { _ in
                KeyframeTrack {
                    SpringKeyframe(jumpHeight, duration: 0.16, spring: .snappy)
                    SpringKeyframe(0.0, duration: 0.5, spring: .bouncy)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.description(of: mood))
    }

    private static func description(of mood: HatMood) -> String {
        switch mood {
        case .contento: "MascaMagic sorride"
        case .penso: "MascaMagic sta pensando"
        case .capito: "MascaMagic ha capito"
        case .occhiolino: "MascaMagic fa l'occhiolino"
        case .scusa: "MascaMagic è dispiaciuto, con gli occhiali storti"
        case .sorpreso: "MascaMagic è sorpreso: gli saltano su gli occhiali"
        case .guardo: "MascaMagic guarda lo schermo con la lente d'ingrandimento"
        case .fatto: "MascaMagic è felice: è fatta"
        case .dubbio: "MascaMagic non ha capito e ha un dubbio"
        case .attenzione: "MascaMagic è serio: attenzione"
        case .grazie: "MascaMagic ha gli occhi a cuore e ringrazia"
        case .ridere: "MascaMagic ride fino alle lacrime"
        case .magia: "MascaMagic fa un po' di magia con la bacchetta"
        case .ciao: "MascaMagic ti saluta con la manina"
        case .leggo: "MascaMagic legge la guida con gli occhiali"
        case .attesa: "MascaMagic aspetta un attimo"
        case .dormo: "MascaMagic dorme"
        case .ascolto: "MascaMagic ti ascolta"
        case .parlo: "MascaMagic ti legge la risposta ad alta voce"
        case .senzaRete: "MascaMagic non ha Internet"
        }
    }
}

/// Disegno vero e proprio. `paperRise` è animabile: il foglio sale con dolcezza.
private struct HatDrawing: View, Animatable {
    var mood: HatMood
    var paperRise: Double
    /// 0 = occhiali sugli occhi; `HatFaces.restingLift` = appoggiati sulla tesa.
    var glassesLift: Double
    var pulse: Double
    /// Gradi di rotazione delle «C» nelle lenti (umore `attesa`).
    var spin: Double

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(paperRise, glassesLift) }
        set {
            paperRise = newValue.first
            glassesLift = newValue.second
        }
    }

    nonisolated private static let coralBase = Color(red: 242 / 255, green: 96 / 255, blue: 74 / 255)
    nonisolated private static let pink = Color(red: 1, green: 211 / 255, blue: 199 / 255)
    nonisolated private static let dark = Color(red: 58 / 255, green: 42 / 255, blue: 42 / 255)
    nonisolated private static let yellow = Color(red: 1, green: 201 / 255, blue: 77 / 255)
    nonisolated private static let paperEdge = Color(red: 213 / 255, green: 207 / 255, blue: 201 / 255)

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let scale = side / 1024
            var c = context
            c.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            c.scaleBy(x: scale, y: scale)
            drawScene(&c)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Scena

    nonisolated private func drawScene(_ c: inout GraphicsContext) {
        // Niente fondo: il personaggio sta da solo, senza il quadrato dell'icona.
        // Un po' più grande, visto che non deve più stare dentro il quadrato.
        c.translateBy(x: 512, y: 486)
        c.scaleBy(x: 1.16, y: 1.16)
        c.translateBy(x: -512, y: -486)

        // Stelline
        drawStar(&c, at: CGPoint(x: 748, y: 220), scale: 1, color: Self.yellow)
        drawStar(&c, at: CGPoint(x: 264, y: 300), scale: 0.68, color: Self.coralBase)
        drawStar(&c, at: CGPoint(x: 806, y: 390), scale: 0.49, color: Self.yellow)

        // Foglio con le righe (dietro al corpo)
        let rise = CGFloat(paperRise)
        let paper = Path(roundedRect: CGRect(x: 350, y: 170 - rise, width: 324, height: 360), cornerRadius: 32)
        c.fill(paper, with: .color(.white))
        // Senza il fondo colorato il foglio bianco ha bisogno di un bordo per staccare.
        c.stroke(paper, with: .color(Self.paperEdge), lineWidth: 6)
        let widths: [CGFloat] = [170, 224, 190, 214, 160]
        let ys: [CGFloat] = [228, 280, 332, 384, 436]
        for (y, w) in zip(ys, widths) {
            c.fill(Path(roundedRect: CGRect(x: 400, y: y - rise, width: w, height: 28), cornerRadius: 14), with: .color(Self.pink))
        }

        // Corpo
        var body = Path()
        body.move(to: CGPoint(x: 322, y: 510))
        body.addLine(to: CGPoint(x: 702, y: 510))
        body.addArc(tangent1End: CGPoint(x: 674, y: 820), tangent2End: CGPoint(x: 350, y: 820), radius: 22)
        body.addArc(tangent1End: CGPoint(x: 350, y: 820), tangent2End: CGPoint(x: 322, y: 510), radius: 22)
        body.closeSubpath()
        c.fill(body, with: .color(Self.dark))

        // Fascia gialla
        var band = Path()
        band.move(to: CGPoint(x: 322, y: 510))
        band.addLine(to: CGPoint(x: 702, y: 510))
        band.addLine(to: CGPoint(x: 696, y: 560))
        band.addLine(to: CGPoint(x: 328, y: 560))
        band.closeSubpath()
        c.fill(band, with: .color(Self.yellow))

        // Tesa
        c.fill(Path(roundedRect: CGRect(x: 232, y: 485, width: 560, height: 50), cornerRadius: 25), with: .color(Self.dark))

        HatFaces.draw(&c, mood: mood, glassesLift: CGFloat(glassesLift), spin: spin)
    }

    nonisolated private func drawStar(_ c: inout GraphicsContext, at center: CGPoint, scale: CGFloat, color: Color) {
        let k = 82 * scale * CGFloat(pulse)
        let n = 10 * scale * CGFloat(pulse)
        var p = Path()
        p.move(to: CGPoint(x: center.x, y: center.y - k))
        p.addQuadCurve(to: CGPoint(x: center.x + k, y: center.y), control: CGPoint(x: center.x + n, y: center.y - n))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + k), control: CGPoint(x: center.x + n, y: center.y + n))
        p.addQuadCurve(to: CGPoint(x: center.x - k, y: center.y), control: CGPoint(x: center.x - n, y: center.y + n))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - k), control: CGPoint(x: center.x - n, y: center.y - n))
        p.closeSubpath()
        c.fill(p, with: .color(color))
    }
}
