import Foundation

/// A followed team's division or conference table.
struct Standings: Identifiable, Hashable {
    struct Row: Identifiable, Hashable {
        let id: String
        let name: String
        let logo: URL?
        let values: [String]
        let isFollowed: Bool
    }

    let team: Team
    /// e.g. "NFC North", "Big Ten Conference".
    let groupName: String
    let columns: [String]
    let rows: [Row]

    var id: Team.ID { team.id }

    /// 1-based place of the followed team in its group.
    var place: Int? {
        rows.firstIndex(where: \.isFollowed).map { $0 + 1 }
    }

    /// e.g. "3rd in NFC North".
    var placeSummary: String {
        guard let place else { return groupName }
        return "\(Self.ordinal(place)) in \(groupName)"
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 10, n % 100) {
        case (_, 11...13): suffix = "th"
        case (1, _): suffix = "st"
        case (2, _): suffix = "nd"
        case (3, _): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }
}

/// How standings are fetched, shown and sorted for each league.
struct StandingsFormat {
    enum Column {
        /// A single ESPN stat (matched by `type`, then `name`).
        case stat(header: String, key: String)
        /// "W-L" built from two stats.
        case record(header: String, wins: String, losses: String)

        var header: String {
            switch self {
            case .stat(let header, _), .record(let header, _, _): header
            }
        }
    }

    /// ESPN `level=3` returns divisions instead of conferences.
    let useDivisions: Bool
    let columns: [Column]
    /// Stat to sort by, highest first; nil keeps ESPN's order.
    let sortKey: String?

    static func forSport(_ espnSportPath: String) -> StandingsFormat {
        if espnSportPath.hasPrefix("soccer/") {
            return StandingsFormat(useDivisions: false, columns: [
                .stat(header: "GP", key: "gamesPlayed"), .stat(header: "W", key: "wins"), .stat(header: "D", key: "ties"),
                .stat(header: "L", key: "losses"), .stat(header: "GD", key: "pointDifferential"), .stat(header: "PTS", key: "points"),
            ], sortKey: "points")
        }
        return switch espnSportPath {
        case "football/nfl":
            StandingsFormat(useDivisions: true, columns: [
                .stat(header: "W", key: "wins"), .stat(header: "L", key: "losses"), .stat(header: "T", key: "ties"),
                .stat(header: "PCT", key: "winPercent"), .stat(header: "STRK", key: "streak"),
            ], sortKey: "winPercent")
        case "hockey/nhl":
            StandingsFormat(useDivisions: true, columns: [
                .stat(header: "GP", key: "gamesPlayed"), .stat(header: "W", key: "wins"), .stat(header: "L", key: "losses"),
                .stat(header: "OTL", key: "otLosses"), .stat(header: "PTS", key: "points"),
            ], sortKey: "points")
        case "football/college-football", "basketball/mens-college-basketball", "basketball/womens-college-basketball":
            StandingsFormat(useDivisions: false, columns: [
                .record(header: "CONF", wins: "vsconf_wins", losses: "vsconf_losses"),
                .stat(header: "OVR", key: "overall"), .stat(header: "STRK", key: "streak"),
            ], sortKey: nil)
        default: // NBA, WNBA, MLB
            StandingsFormat(useDivisions: espnSportPath != "basketball/wnba", columns: [
                .stat(header: "W", key: "wins"), .stat(header: "L", key: "losses"), .stat(header: "PCT", key: "winPercent"),
                .stat(header: "GB", key: "gamesBehind"), .stat(header: "STRK", key: "streak"),
            ], sortKey: "winPercent")
        }
    }
}

extension Team {
    var standingsFormat: StandingsFormat { .forSport(espnSportPath) }

    var standingsURL: URL {
        let level = standingsFormat.useDivisions ? "?level=3" : ""
        return URL(string: "https://site.api.espn.com/apis/v2/sports/\(espnSportPath)/standings\(level)")!
    }
}
