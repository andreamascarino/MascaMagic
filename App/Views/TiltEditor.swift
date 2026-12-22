import MascaMagicCore
import SwiftUI

/// Pagina da girare a mano: si trascina con il mouse attorno al centro oppure si usano i tasti sopra.
/// La griglia resta ferma, per confrontarla con le righe del foglio.
struct TiltEditor: View {
    let image: CGImage
    /// Gradi in senso orario.
    @Binding var tilt: Double
    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = CGFloat(max(image.width, 1)), height = CGFloat(max(image.height, 1))
            let scale = max(min(proxy.size.width / width, proxy.size.height / height), 0.001)
            let size = CGSize(width: width * scale, height: height * scale)
            ZStack {
                Color.white
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .rotationEffect(.degrees(tilt))
                grid(size)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        let start = dragStart ?? tilt
                        dragStart = start
                        let turn = angle(value.location, size) - angle(value.startLocation, size)
                        // Passando dietro al centro l'angolo salta di un giro intero.
                        tilt = ScannedPage.limitedTilt(start + turn.remainder(dividingBy: 360))
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .overlay(Rectangle().strokeBorder(Theme.coral, lineWidth: 3).allowsHitTesting(false))
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .accessibilityLabel("Foglio da girare")
    }

    private func angle(_ point: CGPoint, _ size: CGSize) -> Double {
        atan2(Double(point.y - size.height / 2), Double(point.x - size.width / 2)) * 180 / .pi
    }

    private func grid(_ size: CGSize) -> some View {
        Path { path in
            for step in 1...9 {
                let y = size.height * CGFloat(step) / 10
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
            for step in 1...5 {
                let x = size.width * CGFloat(step) / 6
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x, y: size.height))
            }
        }
        .stroke(Theme.coral.opacity(0.4), lineWidth: 1)
        .allowsHitTesting(false)
    }
}
