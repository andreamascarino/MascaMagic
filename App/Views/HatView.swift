import MascaMagicCore
import SwiftUI

/// Il cappello disegnato con forme SwiftUI su una griglia 1024×1024.
struct HatView: View {
    let mood: HatMood
    var isThinking: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animated = isThinking && !reduceMotion
        let jumpHeight: CGFloat = mood == .fatto ? 0.12 : 0.05
        // Con «riduci movimento» il valore che fa partire il saltello non cambia mai.
        let trigger = reduceMotion ? 0 : (HatMood.allCases.firstIndex(of: mood) ?? 0)
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !animated)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                let tilt = animated ? sin(t * 2.2) * 4 : 0
                let pulse = animated ? 1 + 0.18 * sin(t * 4.5) : 1
                HatDrawing(mood: mood, paperRise: mood == .capito ? 50 : 0, pulse: pulse)
                    .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.35), value: mood)
                    .rotationEffect(.degrees(tilt))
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
        case .contento: "Il cappello sorride"
        case .penso: "Il cappello sta pensando"
        case .capito: "Il cappello ha capito"
        case .occhiolino: "Il cappello fa l'occhiolino"
        case .scusa: "Il cappello è dispiaciuto"
        case .sorpreso: "Il cappello è sorpreso"
        case .guardo: "Il cappello guarda con il monocolo"
        case .fatto: "Il cappello è felice: è fatta"
        }
    }
}

/// Disegno vero e proprio. `paperRise` è animabile: il foglio sale con dolcezza.
private struct HatDrawing: View, Animatable {
    var mood: HatMood
    var paperRise: Double
    var pulse: Double

    var animatableData: Double {
        get { paperRise }
        set { paperRise = newValue }
    }

    nonisolated private static let coralBase = Color(red: 242 / 255, green: 96 / 255, blue: 74 / 255)
    nonisolated private static let pink = Color(red: 1, green: 211 / 255, blue: 199 / 255)
    nonisolated private static let dark = Color(red: 58 / 255, green: 42 / 255, blue: 42 / 255)
    nonisolated private static let yellow = Color(red: 1, green: 201 / 255, blue: 77 / 255)
    nonisolated private static let cheek = Color(red: 1, green: 122 / 255, blue: 89 / 255)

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
        // Fondo
        c.fill(Path(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerRadius: 185), with: .color(Self.coralBase))

        // Stelline
        drawStar(&c, at: CGPoint(x: 748, y: 220), scale: 1, color: Self.yellow)
        drawStar(&c, at: CGPoint(x: 264, y: 300), scale: 0.68, color: .white)
        drawStar(&c, at: CGPoint(x: 806, y: 390), scale: 0.49, color: Self.yellow)

        // Foglio con le righe (dietro al corpo)
        let rise = CGFloat(paperRise)
        c.fill(Path(roundedRect: CGRect(x: 350, y: 170 - rise, width: 324, height: 360), cornerRadius: 32), with: .color(.white))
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

        drawFace(&c)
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

    // MARK: Faccia

    nonisolated private func drawFace(_ c: inout GraphicsContext) {
        let left = CGPoint(x: 456, y: 660)
        let right = CGPoint(x: 568, y: 660)
        let stroke = StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round)

        // Guance
        for center in [CGPoint(x: 404, y: 712), CGPoint(x: 620, y: 712)] {
            c.fill(circle(center, 18), with: .color(Self.cheek))
        }

        switch mood {
        case .contento:
            eye(&c, left, radius: 32)
            eye(&c, right, radius: 32)
            smile(&c, stroke)
        case .penso:
            eye(&c, left, radius: 32, pupil: CGSize(width: 12, height: -18))
            eye(&c, right, radius: 32, pupil: CGSize(width: 12, height: -18))
            line(&c, from: CGPoint(x: 482, y: 732), control: CGPoint(x: 512, y: 740), to: CGPoint(x: 542, y: 732), stroke)
        case .capito:
            eye(&c, left, radius: 38)
            eye(&c, right, radius: 38)
            c.fill(Path(ellipseIn: CGRect(x: 482, y: 724, width: 60, height: 48)), with: .color(Self.cheek))
        case .occhiolino:
            line(&c, from: CGPoint(x: 424, y: 670), control: CGPoint(x: 456, y: 634), to: CGPoint(x: 488, y: 670), thin)
            eye(&c, right, radius: 32)
            smile(&c, stroke)
        case .scusa:
            eye(&c, left, radius: 32, pupil: CGSize(width: 0, height: 12))
            eye(&c, right, radius: 32, pupil: CGSize(width: 0, height: 12))
            line(&c, from: CGPoint(x: 418, y: 622), control: CGPoint(x: 452, y: 606), to: CGPoint(x: 488, y: 596), thin)
            line(&c, from: CGPoint(x: 536, y: 596), control: CGPoint(x: 572, y: 606), to: CGPoint(x: 606, y: 622), thin)
            line(&c, from: CGPoint(x: 462, y: 742), control: CGPoint(x: 512, y: 706), to: CGPoint(x: 562, y: 742), stroke)
        case .sorpreso:
            eye(&c, left, radius: 38, pupilRadius: 11)
            eye(&c, right, radius: 38, pupilRadius: 11)
            c.stroke(circle(CGPoint(x: 512, y: 748), 20), with: .color(.white), style: StrokeStyle(lineWidth: 12))
        case .guardo:
            eye(&c, left, radius: 32, pupil: CGSize(width: -14, height: 12))
            eye(&c, right, radius: 32, pupil: CGSize(width: -14, height: 12))
            c.stroke(circle(right, 44), with: .color(Self.yellow), style: StrokeStyle(lineWidth: 10))
            line(&c, from: CGPoint(x: 476, y: 730), control: CGPoint(x: 512, y: 748), to: CGPoint(x: 548, y: 730), stroke)
        case .fatto:
            line(&c, from: CGPoint(x: 424, y: 674), control: CGPoint(x: 456, y: 628), to: CGPoint(x: 488, y: 674), thin)
            line(&c, from: CGPoint(x: 536, y: 674), control: CGPoint(x: 568, y: 628), to: CGPoint(x: 600, y: 674), thin)
            var mouth = Path()
            mouth.move(to: CGPoint(x: 462, y: 720))
            mouth.addLine(to: CGPoint(x: 562, y: 720))
            mouth.addQuadCurve(to: CGPoint(x: 462, y: 720), control: CGPoint(x: 512, y: 816))
            mouth.closeSubpath()
            c.fill(mouth, with: .color(Self.cheek))
            c.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        }
    }

    nonisolated private func smile(_ c: inout GraphicsContext, _ stroke: StrokeStyle) {
        line(&c, from: CGPoint(x: 462, y: 724), control: CGPoint(x: 512, y: 774), to: CGPoint(x: 562, y: 724), stroke)
    }

    nonisolated private func line(_ c: inout GraphicsContext, from: CGPoint, control: CGPoint, to: CGPoint, _ style: StrokeStyle) {
        var p = Path()
        p.move(to: from)
        p.addQuadCurve(to: to, control: control)
        c.stroke(p, with: .color(.white), style: style)
    }

    nonisolated private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    /// Occhio bianco con pupilla (ritagliata dentro il bianco) e lucina.
    nonisolated private func eye(
        _ c: inout GraphicsContext,
        _ center: CGPoint,
        radius: CGFloat,
        pupil offset: CGSize = .zero,
        pupilRadius: CGFloat = 15
    ) {
        c.fill(circle(center, radius), with: .color(.white))
        var inner = c
        inner.clip(to: circle(center, radius))
        let p = CGPoint(x: center.x + offset.width, y: center.y + offset.height)
        inner.fill(circle(p, pupilRadius), with: .color(Self.dark))
        inner.fill(circle(CGPoint(x: p.x + 5, y: p.y - 5), 5), with: .color(.white))
    }
}
