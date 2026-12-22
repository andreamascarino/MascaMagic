import MascaMagicCore
import SwiftUI

/// Pagina intera con il riquadro da tenere: quattro angoli grandi da trascinare; trascinando dentro
/// il riquadro si sposta tutto. Ciò che resta fuori è scurito.
struct CropEditor: View {
    let image: CGImage
    @Binding var crop: PageCrop
    /// Riquadro all'inizio dello spostamento in corso.
    @State private var dragStart: PageCrop?

    private static let space = "ritaglio"
    private static let handleSize: CGFloat = 30

    var body: some View {
        GeometryReader { proxy in
            let size = fittedSize(in: proxy.size)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: size.width, height: size.height)
                shade(size)
                frame(size)
                ForEach(PageCrop.Corner.allCases, id: \.self) { corner in handle(corner, size) }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: Self.space)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
    }

    private func fittedSize(in available: CGSize) -> CGSize {
        let width = CGFloat(max(image.width, 1)), height = CGFloat(max(image.height, 1))
        let scale = max(min(available.width / width, available.height / height), 0.001)
        return CGSize(width: width * scale, height: height * scale)
    }

    private func rect(_ size: CGSize) -> CGRect {
        CGRect(
            x: crop.left * size.width, y: crop.top * size.height,
            width: crop.width * size.width, height: crop.height * size.height
        )
    }

    private func shade(_ size: CGSize) -> some View {
        Path { path in
            path.addRect(CGRect(origin: .zero, size: size))
            path.addRect(rect(size))
        }
        .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
        .allowsHitTesting(false)
    }

    /// Bordo e griglia in terzi; l'area interna serve a spostare tutto il riquadro.
    private func frame(_ size: CGSize) -> some View {
        let area = rect(size)
        return ZStack {
            Color.white.opacity(0.001)
            Path { path in
                for step in 1...2 {
                    let x = area.width * CGFloat(step) / 3, y = area.height * CGFloat(step) / 3
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: area.height))
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: area.width, y: y))
                }
            }
            .stroke(Theme.coral.opacity(0.45), lineWidth: 1)
            Rectangle().strokeBorder(Theme.coral, lineWidth: 3)
        }
        .frame(width: area.width, height: area.height)
        .contentShape(Rectangle())
        .offset(x: area.minX, y: area.minY)
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    let start = dragStart ?? crop
                    dragStart = start
                    crop = start.shifted(
                        x: Double(value.translation.width / size.width), y: Double(value.translation.height / size.height)
                    )
                }
                .onEnded { _ in dragStart = nil }
        )
    }

    private func handle(_ corner: PageCrop.Corner, _ size: CGSize) -> some View {
        let area = rect(size)
        return ZStack {
            Circle().fill(Color.white)
            Circle().strokeBorder(Theme.coral, lineWidth: 5)
        }
        .frame(width: Self.handleSize, height: Self.handleSize)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        // Bersaglio più grande del cerchio che si vede.
        .padding(10)
        .contentShape(Rectangle())
        .position(x: corner.isLeft ? area.minX : area.maxX, y: corner.isTop ? area.minY : area.maxY)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    crop = crop.moving(
                        corner, toX: Double(value.location.x / size.width), y: Double(value.location.y / size.height)
                    )
                }
        )
        .accessibilityLabel("Angolo \(corner.isTop ? "in alto" : "in basso") a \(corner.isLeft ? "sinistra" : "destra")")
    }
}
