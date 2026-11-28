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
    /// MLB's game ID, used to open this game in the MLB app.
    var mlbGamePk: Int? = nil

    /// Streaming apps that carry this game, best guess first.
    ///
    /// The team's local app (e.g. DAZN for the Timberwolves) is a last resort: if a
    /// national app carries the game, the local feed isn't available, and if no known
    /// app is listed (only the opponent's local channel), the local app is used.
    var watchApps: [StreamingApp] {
        let listed = StreamingApp.apps(forNetworks: networks)
        guard let local = team.localApp else { return listed }
        let national = listed.filter { $0 != local }
        return national.isEmpty ? [local] : national
    }

    /// URLs to try for an app, most specific first:
    /// the network's live channel (when live), ESPN's page for this game, then the app itself.
    func candidateURLs(for app: StreamingApp) -> [URL] {
        let channels = networks
            .filter { StreamingApp.app(forNetwork: $0) == app }
            .compactMap(StreamingApp.channelLink(forNetwork:))
        var gamePage = app == .espn ? [appLink].compactMap { $0 } : []
        if app == .mlb, let pk = mlbGamePk {
            // Same link format Apple's TV app uses to hand a game to the MLB app.
            gamePage.append(URL(string: "mlbatbat://mlbtv?gamepk=\(pk)")!)
            #if !os(tvOS)
            gamePage.append(URL(string: "https://www.mlb.com/tv/g\(pk)")!)
            #endif
        }
        // Before the game starts, the channel is showing something else, so prefer
        // ESPN's game page (it has a Watch button once the game is on).
        let preferred = isLive ? channels + gamePage : gamePage + channels
        return app.candidateURLs(preferred: preferred)
    }

    var matchup: String {
        isHome ? "vs \(opponent)" : "at \(opponent)"
    }
}
