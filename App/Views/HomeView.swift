import AppKit
import SwiftUI

/// Schermata iniziale: tre tasti grandi affiancati.
struct HomeView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 18) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 68, height: 68)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cosa vuoi fare?")
                        .font(.system(size: 34, weight: .bold))
                    Text("Scegli un tasto.")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            HStack(spacing: 22) {
                HomeTile(
                    title: "Scansiona",
                    text: "Metti un foglio nello scanner e fanne una copia sul computer.",
                    systemImage: "scanner"
                ) { model.screen = .scan }
                HomeTile(
                    title: "Converti",
                    text: "Trasforma un documento in PDF, oppure un PDF in testo da modificare.",
                    systemImage: "doc.badge.arrow.up"
                ) { model.screen = .convert }
                HomeTile(
                    title: "Cerca",
                    text: "Ritrova un documento scrivendo di cosa parla.",
                    systemImage: "magnifyingglass"
                ) { model.screen = .search }
            }
            .frame(maxHeight: 340)
            HomeWideTile(
                title: "Chiedi a MascaMagic",
                text: "Hai un dubbio sul Mac? Te lo spiega lui, un passo alla volta."
            ) { model.screen = .assistant }
            HStack(spacing: 10) {
                Circle()
                    .fill(model.selectedEntry == nil ? Theme.lineStrong : Theme.ok)
                    .frame(width: 12, height: 12)
                    .accessibilityHidden(true)
                Text(scannerStatus)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                if model.entries.isEmpty && model.searchTimedOut {
                    Button("Cerca di nuovo lo scanner") { model.searchAgain() }
                        .buttonStyle(BigButtonStyle(height: 48, fontSize: 17))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 44)
        .padding(.vertical, 32)
        .frame(maxWidth: 1180, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
    }

    private var scannerStatus: String {
        if let entry = model.selectedEntry { return "Scanner pronto: \(entry.displayName)" }
        return model.searchTimedOut ? "Nessuno scanner trovato" : "Ricerca dello scanner in corso…"
    }
}

/// Uno dei tre tasti della schermata iniziale.
private struct HomeTile: View {
    let title: String
    let text: String
    let systemImage: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 40, weight: .regular))
                    .foregroundStyle(Theme.coral)
                    .frame(width: 88, height: 88)
                    .background(Theme.coralTint, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 8)
                Text(text)
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(shape.fill(Color.white))
            .overlay(shape.strokeBorder(isHovering ? Theme.coral : Theme.line, lineWidth: isHovering ? 3 : 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

/// Riquadro largo sotto i tre tasti: porta all'assistente.
private struct HomeWideTile: View {
    let title: String
    let text: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button(action: action) {
            HStack(spacing: 22) {
                HatView(mood: .contento, isCrazy: isHovering)
                    .frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(text)
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 26)
            .frame(maxWidth: .infinity, minHeight: 110, maxHeight: 110, alignment: .leading)
            .background(shape.fill(Color.white))
            .overlay(shape.strokeBorder(isHovering ? Theme.coral : Theme.line, lineWidth: isHovering ? 3 : 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
