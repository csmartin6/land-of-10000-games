import Foundation

/// One upcoming (or in-progress) game for a followed team.
struct Game: Identifiable, Hashable {
    let id: String
    let team: Team
    let opponent: String
    let opponentLogo: URL?
    /// Logo of the followed team (Vikings, Illini, …).
    let teamLogo: URL?
    /// Competition from ESPN, e.g. "UEFA Champions League" (nil for most US leagues).
    let competition: String?

    /// League/competition label for this game: the cup or European competition
    /// when it differs from the team's main league, otherwise the team's sport.
    var competitionLabel: String {
        guard let competition, !competition.isEmpty,
              competition.caseInsensitiveCompare(team.sport) != .orderedSame,
              team.espnSportPath.hasPrefix("soccer/")
        else { return team.sport }
        return competition
    }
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
