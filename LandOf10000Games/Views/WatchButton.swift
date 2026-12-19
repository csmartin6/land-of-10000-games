import SwiftUI
import UIKit

/// What a `WatchButton` needs to know about a game.
struct WatchTarget {
    let title: String
    let apps: [StreamingApp]
    /// Links to try for an app, most specific first.
    let urls: (StreamingApp) -> [URL]
    let appLink: URL?
    let webLink: URL?
    /// Whether ESPN's page for the game is worth offering when there's no streaming app.
    var offersGamePage = true

    init(_ game: Game) {
        title = "\(game.team.name) \(game.matchup)"
        apps = game.watchApps
        urls = { game.candidateURLs(for: $0) }
        appLink = game.appLink
        webLink = game.webLink
    }

    init(_ game: WorldGame) {
        title = game.title
        apps = game.watchApps
        urls = { app in
            // While it's on, go straight to the channel where possible.
            let channels = game.isLive
                ? game.networks.filter { StreamingApp.app(forNetwork: $0) == app }.compactMap(StreamingApp.channelLink(forNetwork:)) : []
            return app.candidateURLs(preferred: channels)
        }
        appLink = nil
        webLink = game.webLink
        #if os(tvOS)
        offersGamePage = false // it's a web page, and Apple TV has no browser
        #endif
    }
}

/// A button that opens the streaming app carrying a game.
///
/// One app: opens it. Several: asks which. None known: opens the ESPN game page.
struct WatchButton<Label: View>: View {
    let target: WatchTarget
    @ViewBuilder let label: () -> Label

    init(game: Game, @ViewBuilder label: @escaping () -> Label) {
        self.init(target: WatchTarget(game), label: label)
    }

    init(target: WatchTarget, @ViewBuilder label: @escaping () -> Label) {
        self.target = target
        self.label = label
    }

    @State private var choosingApp = false
    @State private var failedApp: String?
    @State private var hasNoApp = false

    var body: some View {
        Button(action: watch, label: label)
            .confirmationDialog("Watch \(target.title)", isPresented: $choosingApp, titleVisibility: .visible) {
                ForEach(target.apps) { app in
                    Button(app.name) { open(app) }
                }
                if target.offersGamePage { Button("ESPN Game Page") { openGamePage() } }
            }
            .alert("Couldn't open \(failedApp ?? "the app")", isPresented: Binding(
                get: { failedApp != nil }, set: { if !$0 { failedApp = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Make sure it's installed and you're signed in.")
            }
            .alert("No app listed", isPresented: $hasNoApp) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("There's no US streaming app listed for \(target.title).")
            }
    }

    private func watch() {
        switch target.apps.count {
        case 0: if target.offersGamePage { openGamePage() } else { hasNoApp = true }
        case 1: open(target.apps[0])
        default: choosingApp = true
        }
    }

    private func open(_ app: StreamingApp) {
        tryOpen(target.urls(app)) { failedApp = app.name }
    }

    /// No known streaming app: show the game in ESPN (web on iPhone/iPad, ESPN app on Apple TV).
    private func openGamePage() {
        #if os(tvOS)
        let urls = [target.appLink].compactMap { $0 } + StreamingApp.espn.candidateURLs()
        #else
        // ESPN app first; the web page (last) is the fallback in Safari.
        let urls = [target.appLink, target.webLink].compactMap { $0 }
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
