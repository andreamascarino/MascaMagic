import AppKit
import SwiftUI

/// Schermata iniziale: tre tasti grandi affiancati.
struct HomeView: View {
    @Environment(\.uiScale) private var u
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 26 * u) {
            HStack(spacing: 18 * u) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable()
                    .frame(width: 68 * u, height: 68 * u)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cosa vuoi fare?")
                        .font(.system(size: 34 * u, weight: .bold))
                    Text("Scegli un tasto.")
                        .font(.system(size: 18 * u))
                        .foregroundStyle(Theme.inkSoft)
                }
            }
            HStack(spacing: 22 * u) {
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
            .frame(maxHeight: 460 * u)
            HomeWideTile(
                title: "Chiedi a MascaMagic",
                text: "Hai un dubbio sul Mac? Te lo spiega lui, un passo alla volta."
            ) { model.screen = .assistant }
            HStack(spacing: 10 * u) {
                Circle()
                    .fill(model.selectedEntry == nil ? Theme.lineStrong : Theme.ok)
                    .frame(width: 12 * u, height: 12 * u)
                    .accessibilityHidden(true)
                Text(scannerStatus)
                    .font(.system(size: 16 * u))
                    .foregroundStyle(Theme.inkSoft)
                Spacer()
                Text(Self.version)
                    .font(.system(size: 14 * u))
                    .foregroundStyle(Theme.inkSoft)
                if model.entries.isEmpty && model.searchTimedOut {
                    Button("Cerca di nuovo lo scanner") { model.searchAgain() }
                        .buttonStyle(BigButtonStyle(height: 48, fontSize: 17))
                }
            }
        }
        .padding(.horizontal, 44 * u)
        .padding(.vertical, 32 * u)
        .frame(maxWidth: 1600 * u, maxHeight: .infinity, alignment: .top)
        .frame(maxWidth: .infinity)
    }

    /// Il secondo numero sale a ogni DMG: dice quale versione si sta provando.
    private static let version: String = {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Versione \(version) (\(build))"
    }()

    private var scannerStatus: String {
        if let entry = model.selectedEntry { return "Scanner pronto: \(entry.displayName)" }
        return model.searchTimedOut ? "Nessuno scanner trovato" : "Ricerca dello scanner in corso…"
    }
}

/// Uno dei tre tasti della schermata iniziale.
private struct HomeTile: View {
    @Environment(\.uiScale) private var u
    let title: String
    let text: String
    let systemImage: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22 * u, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12 * u) {
                Image(systemName: systemImage)
                    .font(.system(size: 48 * u, weight: .regular))
                    .foregroundStyle(Theme.coral)
                    .frame(width: 104 * u, height: 104 * u)
                    .background(Theme.coralTint, in: RoundedRectangle(cornerRadius: 22 * u, style: .continuous))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 30 * u, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 8 * u)
                Text(text)
                    .font(.system(size: 18 * u))
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(30 * u)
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
    @Environment(\.uiScale) private var u
    let title: String
    let text: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22 * u, style: .continuous)
        Button(action: action) {
            HStack(spacing: 22 * u) {
                HatView(mood: .contento, isCrazy: isHovering)
                    .frame(width: 84 * u, height: 84 * u)
                VStack(alignment: .leading, spacing: 4 * u) {
                    Text(title)
                        .font(.system(size: 26 * u, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(text)
                        .font(.system(size: 18 * u))
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 26 * u)
            .frame(maxWidth: .infinity, minHeight: 110 * u, maxHeight: 110 * u, alignment: .leading)
            .background(shape.fill(Color.white))
            .overlay(shape.strokeBorder(isHovering ? Theme.coral : Theme.line, lineWidth: isHovering ? 3 : 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
