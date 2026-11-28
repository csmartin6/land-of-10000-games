import Foundation

/// One upcoming (or in-progress) game for a followed team.
struct Game: Identifiable, Hashable {
    let id: String
    let team: Team
    let opponent: String
    let opponentLogo: URL?
    let isHome: Bool
    let date: Date
    let isLive: Bool
    /// TV / streaming outlets, e.g. ["Fox"] or ["NHL Net", "MINNHL"].
    let networks: [String]
    /// ESPN game page (opens the ESPN app on iPhone/iPad when installed).
    let webLink: URL?
    /// ESPN app deep link (`sportscenter://…`), tried on Apple TV.
    let appLink: URL?

    /// Streaming apps that carry this game, best guess first.
    var watchApps: [StreamingApp] {
        StreamingApp.apps(forNetworks: networks)
    }

    /// URLs to try for an app; for ESPN, start with the deep link to this exact game.
    func candidateURLs(for app: StreamingApp) -> [URL] {
        app == .espn ? app.candidateURLs(preferred: [appLink].compactMap { $0 }) : app.candidateURLs()
    }

    var matchup: String {
        isHome ? "vs \(opponent)" : "at \(opponent)"
    }
}
