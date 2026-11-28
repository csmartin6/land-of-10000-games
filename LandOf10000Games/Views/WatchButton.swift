import SwiftUI
import UIKit

/// A button that opens the streaming app carrying a game.
///
/// One app: opens it. Several: asks which. None known: opens the ESPN game page.
struct WatchButton<Label: View>: View {
    let game: Game
    @ViewBuilder let label: () -> Label

    @State private var choosingApp = false
    @State private var failedApp: String?

    var body: some View {
        Button(action: watch, label: label)
            .confirmationDialog("Watch \(game.team.name) \(game.matchup)", isPresented: $choosingApp, titleVisibility: .visible) {
                ForEach(game.watchApps) { app in
                    Button(app.name) { open(app) }
                }
                Button("ESPN Game Page") { openGamePage() }
            }
            .alert("Couldn't open \(failedApp ?? "the app")", isPresented: Binding(
                get: { failedApp != nil }, set: { if !$0 { failedApp = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Make sure it's installed and you're signed in.")
            }
    }

    private func watch() {
        switch game.watchApps.count {
        case 0: openGamePage()
        case 1: open(game.watchApps[0])
        default: choosingApp = true
        }
    }

    private func open(_ app: StreamingApp) {
        tryOpen(game.candidateURLs(for: app)) { failedApp = app.name }
    }

    /// No known streaming app: show the game in ESPN (web on iPhone/iPad, ESPN app on Apple TV).
    private func openGamePage() {
        #if os(tvOS)
        let urls = [game.appLink].compactMap { $0 } + StreamingApp.espn.candidateURLs()
        #else
        // ESPN app first; the web page (last) is the fallback in Safari.
        let urls = [game.appLink, game.webLink].compactMap { $0 }
        #endif
        tryOpen(urls) { failedApp = "ESPN" }
    }

    /// Tries each URL until one opens. Web links are opened as universal links only
    /// (handed to the app that claims them) — Apple TV has no browser, so opening them
    /// normally just fails. Only the last URL, the fallback, is opened normally.
    private func tryOpen(_ urls: [URL], onFailure: @escaping () -> Void) {
        Task { @MainActor in
            for (index, url) in urls.enumerated() {
                let isWeb = url.scheme == "https" || url.scheme == "http"
                let appOnly = isWeb && index < urls.count - 1
                let options: [UIApplication.OpenExternalURLOptionsKey: Any] = appOnly ? [.universalLinksOnly: true] : [:]
                if await UIApplication.shared.open(url, options: options) { return }
            }
            onFailure()
        }
    }
}

/// "Watch on Peacock" line, or the raw network names when no app is known.
struct WatchLine: View {
    let game: Game

    var body: some View {
        let apps = game.watchApps
        if !apps.isEmpty {
            Label("Watch on " + apps.map(\.name).joined(separator: " or "), systemImage: "play.tv")
                .font(.caption.bold())
                .foregroundStyle(.tint)
                .lineLimit(1)
        } else if !game.networks.isEmpty {
            Text(game.networks.joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// Opponent logo with a placeholder while it loads.
struct TeamLogo: View {
    let url: URL?
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Image(systemName: "sportscourt")
                .foregroundStyle(.secondary)
        }
        .frame(width: size, height: size)
    }
}
