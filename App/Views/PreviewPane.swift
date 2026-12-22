import MascaMagicCore
import SwiftUI

/// Anteprima a sinistra: pagina scelta in grande, miniature di tutte le pagine sotto.
/// Ogni miniatura ha la spunta per decidere se salvarla e una × grande per eliminarla.
struct PreviewPane: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.pages.isEmpty {
                emptyState
            } else {
                editBar
                Group {
                    if let edit = model.pageEdit {
                        if let image = model.editImage {
                            switch edit {
                            case .crop: CropEditor(image: image, crop: $model.cropDraft)
                            case .tilt: TiltEditor(image: image, tilt: $model.tiltDraft)
                            }
                        } else {
                            ProgressView()
                        }
                    } else {
                        mainImage
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 28 * u)
                .padding(.top, 14 * u)
                .padding(.bottom, 24 * u)
                Rectangle().fill(Theme.lineStrong).frame(height: 1)
                thumbnails
                    .disabled(model.isEditing)
            }
        }
        .background(Theme.panel)
    }

    @ViewBuilder private var emptyState: some View {
        if model.isScanning {
            ContentUnavailableView {
                Label("Acquisizione in corso", systemImage: "doc.viewfinder")
            } description: {
                Text(model.statusMessage)
            }
        } else if model.entries.isEmpty && model.searchTimedOut {
            ContentUnavailableView {
                Label("Nessuno scanner trovato", systemImage: "scanner")
            } description: {
                Text("Controlla che lo scanner sia acceso e collegato alla stessa rete del Mac, poi cerca di nuovo.")
            } actions: {
                Button("Cerca di nuovo") { model.searchAgain() }
            }
        } else if model.entries.isEmpty {
            ContentUnavailableView {
                Label("Ricerca scanner in corso", systemImage: "antenna.radiowaves.left.and.right")
            } description: {
                Text("MascaMagic cerca gli scanner nella rete locale e quelli collegati al Mac.")
            }
        } else {
            ContentUnavailableView {
                Label("Nessuna anteprima", systemImage: "doc.viewfinder")
            } description: {
                Text("Scegli uno scanner a destra e premi Scansiona.")
            }
        }
    }

    private var currentPage: ScannedPage? {
        model.pages.first { $0.id == model.selectedPageID } ?? model.pages.last
    }

    /// Tasti per ritagliare e girare a mano, sopra la pagina e sempre alla stessa altezza.
    private var editBar: some View {
        HStack(spacing: 14 * u) {
            if let edit = model.pageEdit {
                Button("Annulla") { model.cancelEdit() }
                    .buttonStyle(BigButtonStyle())
                    .keyboardShortcut(.cancelAction)
                switch edit {
                case .crop:
                    Button("Tutta la pagina") { model.cropDraft = .full }
                        .buttonStyle(BigButtonStyle())
                case .tilt:
                    tiltButton("rotate.left", by: -0.5, help: "Gira un poco a sinistra")
                    Slider(value: $model.tiltDraft, in: -ScannedPage.maxManualTilt...ScannedPage.maxManualTilt)
                        .controlSize(.large)
                        .frame(minWidth: 80 * u, maxWidth: 240 * u)
                        .accessibilityLabel("Rotazione del foglio")
                    tiltButton("rotate.right", by: 0.5, help: "Gira un poco a destra")
                }
                Button { model.confirmEdit() } label: {
                    BigLabel(edit == .crop ? "Ritaglia qui" : "Va bene", systemImage: "checkmark")
                }
                .buttonStyle(BigButtonStyle(kind: .primary))
                .disabled(model.editImage == nil)
            } else if let page = currentPage {
                Button { model.startEdit(.crop, on: page.id) } label: {
                    BigLabel(page.crop == nil ? "Ritaglia" : "Cambia il ritaglio", systemImage: "crop")
                }
                .buttonStyle(BigButtonStyle(minWidth: 250))
                .help("Scegli con il mouse quale parte della pagina tenere.")
                Button { model.startEdit(.tilt, on: page.id) } label: { BigLabel("Ruota", systemImage: "rotate.right") }
                    .buttonStyle(BigButtonStyle(minWidth: 150))
                    .help("Gira il foglio a mano di pochi gradi, per metterlo dritto.")
            }
        }
        .disabled(model.isBusy)
        .frame(maxWidth: .infinity, minHeight: 52 * u, alignment: .center)
        .padding(.horizontal, 20 * u)
        .padding(.top, 16 * u)
    }

    private func tiltButton(_ systemImage: String, by degrees: Double, help: String) -> some View {
        Button { model.tiltDraft = ScannedPage.limitedTilt(model.tiltDraft + degrees) } label: { Image(systemName: systemImage) }
            .buttonStyle(BigButtonStyle())
            .help(help)
            .accessibilityLabel(help)
    }

    @ViewBuilder private var mainImage: some View {
        if let page = currentPage, let image = model.previews[page.id] {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .shadow(radius: 3)
                .contextMenu {
                    Button("Gira la pagina") { model.rotatePage(page.id) }.disabled(model.isBusy)
                    deleteButton(for: page)
                }
        } else {
            ProgressView()
        }
    }

    private var thumbnails: some View {
        HStack(spacing: 0) {
          ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 14 * u) {
                    ForEach(model.pages) { page in
                        Thumbnail(
                            model: model,
                            page: page,
                            isSelected: page.id == currentPage?.id
                        )
                        .id(page.id)
                    }
                }
                .padding(.horizontal, 24 * u)
                .padding(.vertical, 16 * u)
            }
            .onChange(of: model.pages.count) {
                if let last = model.pages.last { withAnimation { proxy.scrollTo(last.id, anchor: .trailing) } }
            }
          }
          if model.pages.count > 1 {
              Button(model.allPagesChecked ? "Togli tutte" : "Seleziona tutte") { model.toggleAllChecked() }
                  .buttonStyle(BigButtonStyle(height: 48, fontSize: 16))
                  .disabled(model.isBusy)
                  .padding(.horizontal, 20 * u)
          }
        }
        .frame(height: 168 * u)
    }

    private func deleteButton(for page: ScannedPage) -> some View {
        Button("Elimina pagina \(model.pageNumber(of: page))", role: .destructive) {
            model.deletePage(page.id)
        }
        .disabled(model.isBusy)
    }
}

/// Miniatura di una pagina: clic per vederla in grande, spunta in alto a sinistra per decidere se salvarla,
/// freccia tonda in basso a destra per girarla, × grande al passaggio del mouse per eliminarla.
private struct Thumbnail: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel
    let page: ScannedPage
    let isSelected: Bool
    @State private var isHovering = false

    private var isChecked: Bool { model.checkedPageIDs.contains(page.id) }
    private var number: Int { model.pageNumber(of: page) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14 * u, style: .continuous)
        Button {
            model.selectedPageID = page.id
        } label: {
            VStack(spacing: 6 * u) {
                Group {
                    if let image = model.previews[page.id] {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(width: 68 * u, height: 92 * u)
                .opacity(isChecked ? 1 : 0.55)
                Text("Pagina \(number)")
                    .font(.system(size: 15 * u, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 12 * u)
            .padding(.top, 10 * u)
            .padding(.bottom, 6 * u)
            .background(shape.fill(isChecked ? Theme.coralTint : Color.clear))
            .overlay(shape.strokeBorder(isChecked ? Theme.coral : (isSelected ? Theme.inkSoft : Color.clear), lineWidth: 3))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help("Mostra la pagina \(number) in grande")
        .overlay(alignment: .topLeading) {
            Button {
                model.toggleChecked(page.id)
            } label: {
                ZStack {
                    Circle().fill(isChecked ? Theme.coral : Color.white)
                    Circle().strokeBorder(isChecked ? Theme.coral : Theme.inkSoft, lineWidth: 2)
                    if isChecked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14 * u, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 30 * u, height: 30 * u)
                .padding(4 * u)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isBusy)
            .help(isChecked ? "Togli la pagina \(number) dal file da salvare" : "Metti la pagina \(number) nel file da salvare")
            .accessibilityLabel(isChecked ? "Pagina \(number) selezionata" : "Pagina \(number) non selezionata")
        }
        .overlay(alignment: .bottomTrailing) {
            // Sempre visibile, a differenza della ×: girare una pagina non fa danni.
            Button {
                model.rotatePage(page.id)
            } label: {
                ZStack {
                    Circle().fill(Color.white)
                    Circle().strokeBorder(Theme.coral, lineWidth: 2)
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16 * u, weight: .heavy))
                        .foregroundStyle(Theme.coral)
                }
                .frame(width: 34 * u, height: 34 * u)
                .padding(4 * u)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isBusy)
            .help("Gira la pagina \(number)")
            .accessibilityLabel("Gira la pagina \(number)")
            .padding(.bottom, 26 * u)
        }
        .overlay(alignment: .topTrailing) {
            if isHovering && !model.isBusy {
                Button {
                    model.deletePage(page.id)
                } label: {
                    ZStack {
                        Circle().fill(Theme.ink)
                        Circle().strokeBorder(Color.white, lineWidth: 3)
                        Image(systemName: "xmark")
                            .font(.system(size: 17 * u, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 40 * u, height: 40 * u)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                }
                .buttonStyle(.plain)
                .help("Elimina la pagina \(number)")
                .accessibilityLabel("Elimina la pagina \(number)")
                .padding(2 * u)
            }
        }
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("Gira la pagina \(number)") { model.rotatePage(page.id) }.disabled(model.isBusy)
            Button("Elimina pagina \(number)", role: .destructive) {
                model.deletePage(page.id)
            }
            .disabled(model.isBusy)
        }
    }
}
