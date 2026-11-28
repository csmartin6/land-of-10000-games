import SwiftUI

/// A button that opens the streaming app carrying a game.
///
/// One app: opens it. Several: asks which. None known: opens the ESPN game page.
struct WatchButton<Label: View>: View {
    let game: Game
    @ViewBuilder let label: () -> Label

    @Environment(\.openURL) private var openURL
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
        let urls = [game.webLink, game.appLink].compactMap { $0 }
        #endif
        tryOpen(urls) { failedApp = "ESPN" }
    }

    /// Tries each URL until one opens.
    private func tryOpen(_ urls: [URL], onFailure: @escaping () -> Void) {
        guard let url = urls.first else { return onFailure() }
        openURL(url) { accepted in
            if !accepted { tryOpen(Array(urls.dropFirst()), onFailure: onFailure) }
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
