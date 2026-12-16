import MascaMagicCore
import SwiftUI

/// Facce del cappello nello stile «squadrato dolce», su griglia 1024×1024.
/// Le coordinate seguono lo script `gen_situazioni.py`; gli occhiali (montatura gialla)
/// stanno sugli occhi solo per gli umori con `portaGliOcchiali`, altrimenti sulla tesa.
enum HatFaces {
    nonisolated private static let white = Color.white
    nonisolated private static let dark = Color(red: 58 / 255, green: 42 / 255, blue: 42 / 255)
    nonisolated private static let coral = Color(red: 1, green: 122 / 255, blue: 89 / 255)
    nonisolated private static let yellow = Color(red: 1, green: 201 / 255, blue: 77 / 255)
    nonisolated private static let red = Color(red: 224 / 255, green: 65 / 255, blue: 58 / 255)
    nonisolated private static let pink = Color(red: 1, green: 211 / 255, blue: 199 / 255)
    nonisolated private static let fog = Color(red: 228 / 255, green: 218 / 255, blue: 214 / 255)
    nonisolated private static let tear = Color(red: 191 / 255, green: 227 / 255, blue: 245 / 255)

    /// Centri delle lenti e altezza degli occhi.
    nonisolated private static let lensX: [CGFloat] = [450, 574]
    nonisolated private static let eyeY: CGFloat = 650
    /// Di quanto la montatura sta più in alto quando è appoggiata sulla tesa.
    nonisolated static let restingLift: CGFloat = 138

    /// `glassesLift`: da 0 (occhiali sugli occhi) a `restingLift` (sulla tesa).
    /// `spin`: gradi di rotazione delle «C» di `attesa`.
    nonisolated static func draw(_ c: inout GraphicsContext, mood: HatMood, glassesLift: CGFloat, spin: Double) {
        // Occhi, pupille e montatura: nei casi «scusa» e «sorpreso» si muovono insieme.
        var g = c
        switch mood {
        case .scusa:
            g.translateBy(x: 512, y: eyeY)
            g.rotate(by: .degrees(9))
            g.translateBy(x: -512, y: -eyeY)
        case .sorpreso:
            g.translateBy(x: 0, y: -26)
        default:
            break
        }
        drawEyes(&g, mood: mood, spin: spin)
        drawGlasses(&g, lift: glassesLift)
        drawRest(&c, mood: mood)
    }

    // MARK: Occhi

    nonisolated private static func drawEyes(_ c: inout GraphicsContext, mood: HatMood, spin: Double) {
        switch mood {
        case .guardo:
            whiteEyes(&c, only: [0])
            pupils(&c, dx: 10, which: [0])
        case .senzaRete:
            whiteEyes(&c, color: fog)
            st(&c, "M428 664 L470 636 M552 664 L594 636", 8, white)
        case .ciao:
            whiteEyes(&c)
            st(&c, "M426 658 Q450 634 474 658", 11, dark)
            pupils(&c, which: [1])
        case .contento, .leggo, .parlo, .ascolto, .occhiolino, .penso, .dubbio, .scusa, .sorpreso, .capito, .attenzione:
            whiteEyes(&c)
            switch mood {
            case .penso: pupils(&c, dx: 10, dy: -12)
            case .leggo: pupils(&c, dx: 0, dy: 16)
            case .capito: pupils(&c, size: 44)
            case .scusa: pupils(&c, dx: -8, dy: 12)
            case .dubbio: pupils(&c, dx: 2, dy: 2, size: 26)
            case .sorpreso: pupils(&c, dx: 2, dy: 6, size: 22)
            case .attenzione: pupils(&c, dx: 2, dy: 6)
            case .ascolto: pupils(&c, dx: -8, dy: 2)
            case .occhiolino:
                pupils(&c, which: [0])
                st(&c, "M550 658 Q574 634 598 658", 11, dark)
            default: pupils(&c)
            }
        case .fatto:
            whiteEyes(&c)
            for cx in lensX { st(&c, "M \(cx - 24) \(eyeY + 12) Q \(cx) \(eyeY - 22) \(cx + 24) \(eyeY + 12)", 11, dark) }
        case .dormo:
            whiteEyes(&c)
            for cx in lensX { st(&c, "M \(cx - 24) \(eyeY - 4) Q \(cx) \(eyeY + 22) \(cx + 24) \(eyeY - 4)", 11, dark) }
        case .grazie:
            whiteEyes(&c)
            for cx in lensX { heart(&c, cx) }
        case .magia:
            whiteEyes(&c)
            for cx in lensX { star(&c, cx, eyeY, 0.3, red) }
        case .attesa:
            whiteEyes(&c)
            for cx in lensX { spinner(&c, cx, degrees: spin) }
        case .ridere:
            whiteEyes(&c)
            st(&c, "M430 632 L466 650 L430 668", 11, dark)
            st(&c, "M594 632 L558 650 L594 668", 11, dark)
        }
    }

    nonisolated private static func whiteEyes(_ c: inout GraphicsContext, only: [Int] = [0, 1], color: Color = white) {
        for i in only { fillRR(&c, lensX[i] - 48, eyeY - 42, 96, 84, 22, color) }
    }

    /// Pupilla quadrata scura con la lucina.
    nonisolated private static func pupils(
        _ c: inout GraphicsContext, dx: CGFloat = 2, dy: CGFloat = 4, size s: CGFloat = 34, which: [Int] = [0, 1]
    ) {
        for i in which {
            let cx = lensX[i]
            fillRR(&c, cx - s / 2 + dx, eyeY - s / 2 + dy, s, s, s * 0.27, dark)
            fillRR(&c, cx + dx + s / 2 - 14, eyeY + dy - s / 2 + 5, 10, 10, 3, white)
        }
    }

    /// Una «C» aperta in basso a sinistra che gira.
    nonisolated private static func spinner(_ c: inout GraphicsContext, _ cx: CGFloat, degrees: Double) {
        var p = Path()
        let steps = 24
        for i in 0...steps {
            let a = (180 + 270 * Double(i) / Double(steps)) * .pi / 180
            let pt = CGPoint(x: cx + 18 * CGFloat(cos(a)), y: eyeY + 18 * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        var g = c
        g.translateBy(x: cx, y: eyeY)
        g.rotate(by: .degrees(degrees))
        g.translateBy(x: -cx, y: -eyeY)
        g.stroke(p, with: .color(dark), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
    }

    // MARK: Occhiali

    /// Montatura gialla senza riempimento. Con `lift` = `restingLift` sta sulla tesa, inclinata di 4°.
    nonisolated private static func drawGlasses(_ c: inout GraphicsContext, lift: CGFloat) {
        let t = max(0, min(1, lift / restingLift))
        var g = c
        g.translateBy(x: 0, y: -restingLift * t)
        g.translateBy(x: 512, y: eyeY)
        g.rotate(by: .degrees(-4 * t))
        g.translateBy(x: -512, y: -eyeY)
        for cx in lensX { strokeRR(&g, cx - 48, eyeY - 42, 96, 84, 22, yellow, 10) }
        st(&g, "M498 648 H526", 10, yellow)
    }

    // MARK: Bocca, guance e oggetti

    nonisolated private static func drawRest(_ c: inout GraphicsContext, mood: HatMood) {
        switch mood {
        case .contento:
            blush(&c); smile(&c)
        case .ciao:
            blush(&c); smile(&c); hand(&c)
        case .penso:
            brow(&c, 1, 7)
            st(&c, "M490 744 H534", 14)
            for (x, y, r) in [(722, 566, 14), (758, 516, 22), (806, 446, 36)] as [(CGFloat, CGFloat, CGFloat)] {
                circle(&c, x, y, r, white, stroke: dark, lineWidth: 5)
            }
        case .leggo:
            blush(&c); book(&c)
        case .guardo:
            magnifier(&c)
            fillRR(&c, 486, 728, 34, 30, 10, coral)
        case .capito:
            blush(&c)
            fillRR(&c, 484, 718, 56, 46, 12, coral)
            star(&c, 512, 432, 0.62, yellow)
            st(&c, "M430 440 L396 424 M594 440 L628 424", 10, yellow)
        case .fatto:
            blush(&c); bigMouth(&c); confetti(&c)
        case .scusa:
            st(&c, "M472 746 Q486 730 500 746 T528 746 T556 746", 12)
            drop(&c, 716, 610, 2.2)
        case .dubbio:
            brow(&c, 0, -8)
            st(&c, "M486 748 L536 738", 14)
            questionMark(&c)
        case .sorpreso:
            st(&c, "M410 706 v16 M450 712 v16 M574 712 v16 M614 706 v16", 7, yellow)
            strokeRR(&c, 488, 724, 48, 44, 18, white, 11)
        case .occhiolino:
            blush(&c)
            st(&c, "M478 730 Q520 766 556 720", 14)
            star(&c, 760, 520, 0.6, yellow)
        case .attesa:
            st(&c, "M490 744 H534", 14)
            for x: CGFloat in [716, 756, 796] { fillRR(&c, x, 440, 26, 26, 7, red) }
        case .dormo:
            blush(&c)
            fillRR(&c, 500, 734, 24, 22, 9, white)
            zeta(&c, at: CGPoint(x: 700, y: 590), width: 52, height: 65, line: 14)
            zeta(&c, at: CGPoint(x: 762, y: 520), width: 34, height: 36, line: 11)
            zeta(&c, at: CGPoint(x: 806, y: 468), width: 24, height: 26, line: 8)
        case .ascolto:
            blush(&c); smile(&c)
            waves(&c, 248, 1)
        case .parlo:
            blush(&c)
            fillPath(&c, "M470 718 H554 V736 Q554 768 524 768 H500 Q470 768 470 736 Z", coral)
            fillRR(&c, 494, 748, 36, 20, 9, red)
            waves(&c, 716, 1)
        case .attenzione:
            brow(&c, 0, 9); brow(&c, 1, -9)
            st(&c, "M490 744 H534", 14)
            warningTriangle(&c)
        case .grazie:
            blush(&c); bigMouth(&c)
        case .magia:
            blush(&c); bigMouth(&c); wand(&c)
        case .senzaRete:
            st(&c, "M476 754 V744 Q476 728 492 728 H532 Q548 728 548 744 V754", 14)
            var g = c
            g.translateBy(x: -330, y: -260)
            g.scaleBy(x: 1.45, y: 1.45)
            st(&g, "M716 520 Q760 480 804 520", 10, red)
            st(&g, "M734 544 Q760 522 786 544", 10, red)
            circle(&g, 760, 566, 8, red)
            st(&g, "M712 580 L808 470", 10, dark)
        case .ridere:
            blush(&c); bigMouth(&c)
            drop(&c, 296, 660, 2)
            drop(&c, 728, 660, 2)
        }
    }

    nonisolated private static func blush(_ c: inout GraphicsContext) {
        fillRR(&c, 366, 712, 34, 18, 7, coral.opacity(0.85))
        fillRR(&c, 624, 712, 34, 18, 7, coral.opacity(0.85))
    }

    nonisolated private static func smile(_ c: inout GraphicsContext) {
        st(&c, "M474 722 V734 Q474 752 492 752 H532 Q550 752 550 734 V722", 14)
    }

    nonisolated private static func bigMouth(_ c: inout GraphicsContext) {
        fillPath(&c, "M460 716 H564 V734 Q564 768 530 768 H494 Q460 768 460 734 Z", coral)
        fillRR(&c, 460, 716, 104, 16, 5, white)
    }

    nonisolated private static func brow(_ c: inout GraphicsContext, _ i: Int, _ tilt: CGFloat) {
        let cx = lensX[i]
        st(&c, "M \(cx - 38) \(586 + tilt) L \(cx + 38) \(586 - tilt)", 12)
    }

    nonisolated private static func waves(_ c: inout GraphicsContext, _ x: CGFloat, _ sign: CGFloat) {
        for k in 0..<3 {
            let kk = CGFloat(k)
            let px = x + sign * kk * 30
            st(&c, "M \(px) \(620 - kk * 14) Q \(x + sign * (kk * 30 + 22)) 660 \(px) \(700 + kk * 14)", 10, red)
        }
    }

    nonisolated private static func heart(_ c: inout GraphicsContext, _ cx: CGFloat) {
        var g = c
        g.translateBy(x: cx, y: eyeY - 2)
        g.scaleBy(x: 2.3, y: 2.3)
        g.fill(svgPath("M0 10 C-18 -4 -8 -18 0 -7 C8 -18 18 -4 0 10Z"), with: .color(red))
    }

    nonisolated private static func star(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ color: Color) {
        var g = c
        g.translateBy(x: x, y: y)
        g.scaleBy(x: s, y: s)
        g.fill(svgPath("M0 -82 Q11.5 -11.5 82 0 Q11.5 11.5 0 82 Q-11.5 11.5 -82 0 Q-11.5 -11.5 0 -82Z"), with: .color(color))
    }

    nonisolated private static func drop(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ s: CGFloat) {
        var g = c
        g.translateBy(x: x, y: y)
        g.scaleBy(x: s, y: s)
        let p = svgPath("M0 -22 Q16 4 0 14 Q-16 4 0 -22Z")
        g.fill(p, with: .color(tear))
        g.stroke(p, with: .color(dark), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
    }

    /// Manina che saluta.
    nonisolated private static func hand(_ c: inout GraphicsContext) {
        var g = c
        g.translateBy(x: 782, y: 620)
        g.rotate(by: .degrees(18))
        g.scaleBy(x: 1.7, y: 1.7)
        fillRR(&g, -24, -34, 48, 62, 22, white)
        strokeRR(&g, -24, -34, 48, 62, 22, dark, 6)
        circle(&g, -26, 6, 12, white, stroke: dark, lineWidth: 6)
        st(&c, "M716 548 Q734 516 764 508", 10, red)
        st(&c, "M820 520 Q846 536 856 566", 10, red)
    }

    nonisolated private static func confetti(_ c: inout GraphicsContext) {
        let items: [(CGFloat, CGFloat, Double, Color)] = [
            (230, 450, 20, red), (290, 580, -30, yellow), (210, 700, 50, dark),
            (800, 450, -20, yellow), (740, 580, 35, red), (820, 700, -50, dark),
            (380, 420, 70, yellow), (650, 420, -65, red), (512, 410, 10, dark)
        ]
        for (x, y, r, color) in items {
            var g = c
            g.translateBy(x: x, y: y)
            g.rotate(by: .degrees(r))
            fillRR(&g, -18, -10, 36, 20, 6, color)
        }
    }

    nonisolated private static func book(_ c: inout GraphicsContext) {
        for x: CGFloat in [430, 514] {
            fillRR(&c, x, 764, 80, 62, 6, white)
            strokeRR(&c, x, 764, 80, 62, 6, red, 8)
        }
        for x: CGFloat in [448, 532] {
            for y: CGFloat in [784, 798, 812] { st(&c, "M \(x) \(y) h44", 6, pink) }
        }
    }

    /// Lente d'ingrandimento sull'occhio destro.
    nonisolated private static func magnifier(_ c: inout GraphicsContext) {
        circle(&c, 574, 650, 60, white, stroke: yellow, lineWidth: 14)
        st(&c, "M620 696 L672 752", 20, yellow)
        fillRR(&c, 551, 629, 46, 46, 12, dark)
        fillRR(&c, 579, 635, 13, 13, 4, white)
    }

    nonisolated private static func warningTriangle(_ c: inout GraphicsContext) {
        let p = svgPath("M760 470 L816 566 H704 Z")
        c.fill(p, with: .color(yellow))
        c.stroke(p, with: .color(dark), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        fillRR(&c, 754, 500, 12, 34, 5, dark)
        circle(&c, 760, 548, 7, dark)
    }

    nonisolated private static func wand(_ c: inout GraphicsContext) {
        st(&c, "M690 740 L800 560", 16, dark)
        st(&c, "M784 586 L800 560", 16, white)
        star(&c, 812, 528, 0.5, yellow)
    }

    /// «?» tracciato (niente testo, così non dipende dai caratteri).
    nonisolated private static func questionMark(_ c: inout GraphicsContext) {
        var g = c
        g.translateBy(x: 716, y: 600)
        g.rotate(by: .degrees(12))
        st(&g, "M6 -105 Q6 -145 45 -145 Q88 -145 88 -105 Q88 -78 50 -62 Q40 -56 40 -38", 22, red)
        circle(&g, 40, -6, 12, red)
    }

    /// «Z» tracciata con la base in `at`.
    nonisolated private static func zeta(_ c: inout GraphicsContext, at: CGPoint, width w: CGFloat, height h: CGFloat, line: CGFloat) {
        var g = c
        g.translateBy(x: at.x, y: at.y)
        g.rotate(by: .degrees(-8))
        st(&g, "M0 \(-h) H \(w) L0 0 H \(w)", line, red)
    }

    // MARK: Primitive

    nonisolated private static func fillRR(
        _ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Color
    ) {
        c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(color))
    }

    nonisolated private static func strokeRR(
        _ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat,
        _ color: Color, _ lineWidth: CGFloat
    ) {
        c.stroke(
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r),
            with: .color(color),
            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        )
    }

    nonisolated private static func circle(
        _ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color,
        stroke: Color? = nil, lineWidth: CGFloat = 0
    ) {
        let p = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        c.fill(p, with: .color(color))
        if let stroke { c.stroke(p, with: .color(stroke), style: StrokeStyle(lineWidth: lineWidth)) }
    }

    nonisolated private static func fillPath(_ c: inout GraphicsContext, _ d: String, _ color: Color) {
        c.fill(svgPath(d), with: .color(color))
    }

    /// Tratto con capi arrotondati (come i `<path>` dello script).
    nonisolated private static func st(_ c: inout GraphicsContext, _ d: String, _ width: CGFloat = 14, _ color: Color = white) {
        c.stroke(svgPath(d), with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    /// Lettore minimo dei percorsi SVG: M L H V Q T C Z (maiuscole) e l h v (relativi).
    /// I numeri sono separati da spazi.
    nonisolated private static func svgPath(_ d: String) -> Path {
        var tokens: [String] = []
        var number = ""
        func flush() {
            if !number.isEmpty { tokens.append(number); number = "" }
        }
        for ch in d {
            if ch.isLetter {
                flush()
                tokens.append(String(ch))
            } else if ch == " " || ch == "," {
                flush()
            } else {
                number.append(ch)
            }
        }
        flush()

        var path = Path()
        var i = 0
        var cmd = "M"
        var pt = CGPoint.zero
        var lastControl: CGPoint?
        func num() -> CGFloat {
            defer { i += 1 }
            return i < tokens.count ? CGFloat(Double(tokens[i]) ?? 0) : 0
        }
        while i < tokens.count {
            if let first = tokens[i].first, first.isLetter {
                cmd = tokens[i]
                i += 1
                if cmd == "Z" || cmd == "z" {
                    path.closeSubpath()
                    lastControl = nil
                    continue
                }
            }
            switch cmd {
            case "M":
                pt = CGPoint(x: num(), y: num())
                path.move(to: pt)
                cmd = "L"
                lastControl = nil
            case "L":
                pt = CGPoint(x: num(), y: num())
                path.addLine(to: pt)
                lastControl = nil
            case "l":
                pt = CGPoint(x: pt.x + num(), y: pt.y + num())
                path.addLine(to: pt)
                lastControl = nil
            case "H":
                pt = CGPoint(x: num(), y: pt.y)
                path.addLine(to: pt)
                lastControl = nil
            case "h":
                pt = CGPoint(x: pt.x + num(), y: pt.y)
                path.addLine(to: pt)
                lastControl = nil
            case "V":
                pt = CGPoint(x: pt.x, y: num())
                path.addLine(to: pt)
                lastControl = nil
            case "v":
                pt = CGPoint(x: pt.x, y: pt.y + num())
                path.addLine(to: pt)
                lastControl = nil
            case "Q":
                let ctl = CGPoint(x: num(), y: num())
                pt = CGPoint(x: num(), y: num())
                path.addQuadCurve(to: pt, control: ctl)
                lastControl = ctl
            case "T":
                let ctl = lastControl.map { CGPoint(x: 2 * pt.x - $0.x, y: 2 * pt.y - $0.y) } ?? pt
                pt = CGPoint(x: num(), y: num())
                path.addQuadCurve(to: pt, control: ctl)
                lastControl = ctl
            case "C":
                let c1 = CGPoint(x: num(), y: num())
                let c2 = CGPoint(x: num(), y: num())
                pt = CGPoint(x: num(), y: num())
                path.addCurve(to: pt, control1: c1, control2: c2)
                lastControl = nil
            default:
                i = tokens.count
            }
        }
        return path
    }
}
