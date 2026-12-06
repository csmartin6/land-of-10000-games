import Foundation

/// The tables that decide whether a followed team reaches the postseason.
struct Standings: Identifiable, Hashable {
    /// Where a team stands if the season ended today.
    enum Outlook: Hashable {
        case qualifying, playIn, relegation, none
    }

    struct Row: Identifiable, Hashable {
        let id: String
        let name: String
        let logo: URL?
        let values: [String]
        let isFollowed: Bool
        let outlook: Outlook
    }

    struct Table: Identifiable, Hashable {
        /// e.g. "NFC North", "Western Conference".
        let name: String
        let rows: [Row]

        var id: String { name }

        /// e.g. "3rd in NFC North".
        var placeSummary: String {
            guard let index = rows.firstIndex(where: \.isFollowed) else { return name }
            return "\(Standings.ordinal(index + 1)) in \(name)"
        }
    }

    let team: Team
    /// e.g. "In playoff position" or "No. 4 in the AP poll".
    let status: String?
    /// How teams get in, e.g. "Division winners and 3 wild cards per conference".
    let rule: String
    let columns: [String]
    let tables: [Table]

    var id: Team.ID { team.id }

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

/// How each league's standings are fetched, shown, and turned into postseason places.
struct StandingsFormat {
    struct Column {
        let header: String
        /// ESPN stat, matched by `type`, then `name`.
        let key: String
    }

    enum Qualification {
        /// Top `spots` of the final table; the next `playIn` get a play-in.
        case top(_ spots: Int, playIn: Int = 0)
        /// Top `perDivision` of each division, then `wildCards` more from the conference.
        case divisions(perDivision: Int, wildCards: Int)
        /// ESPN's notes on each row: European places and relegation.
        case europeanPlaces
        /// Chosen by committee: show the poll rank, and mark teams in the bracket if there is one.
        case committee(poll: String, pollName: String, bracket: String?)
    }

    /// ESPN grouping: 1 = whole league, 2 = conferences, 3 = divisions within conferences.
    let level: Int
    let columns: [Column]
    /// ESPN stat holding the team's rank, 1 = best (tiebreakers applied).
    let rankKey: String
    let qualification: Qualification
    let rule: String

    private static let winLoss = [
        Column(header: "W", key: "wins"), Column(header: "L", key: "losses"), Column(header: "PCT", key: "winPercent"),
        Column(header: "GB", key: "gamesBehind"), Column(header: "STRK", key: "streak"),
    ]
    private static let soccer = [
        Column(header: "GP", key: "gamesPlayed"), Column(header: "W", key: "wins"), Column(header: "D", key: "ties"),
        Column(header: "L", key: "losses"), Column(header: "GD", key: "pointDifferential"), Column(header: "PTS", key: "points"),
    ]
    private static let college = [
        Column(header: "CONF", key: "vsconf"), Column(header: "OVR", key: "overall"), Column(header: "STRK", key: "streak"),
    ]

    static func forSport(_ espnSportPath: String) -> StandingsFormat {
        switch espnSportPath {
        case "football/nfl":
            StandingsFormat(level: 3, columns: [
                Column(header: "W", key: "wins"), Column(header: "L", key: "losses"), Column(header: "T", key: "ties"),
                Column(header: "PCT", key: "winPercent"), Column(header: "STRK", key: "streak"),
            ], rankKey: "playoffseed", qualification: .divisions(perDivision: 1, wildCards: 3),
            rule: "4 division winners and 3 wild cards make it")
        case "baseball/mlb":
            StandingsFormat(level: 3, columns: winLoss, rankKey: "playoffseed",
                            qualification: .divisions(perDivision: 1, wildCards: 3),
                            rule: "3 division winners and 3 wild cards make it")
        case "hockey/nhl":
            StandingsFormat(level: 3, columns: [
                Column(header: "GP", key: "gamesPlayed"), Column(header: "W", key: "wins"), Column(header: "L", key: "losses"),
                Column(header: "OTL", key: "otLosses"), Column(header: "PTS", key: "points"),
            ], rankKey: "playoffseed", qualification: .divisions(perDivision: 3, wildCards: 2),
            rule: "Top 3 in each division and 2 wild cards make it")
        case "basketball/nba":
            StandingsFormat(level: 2, columns: winLoss, rankKey: "playoffseed", qualification: .top(6, playIn: 4),
                            rule: "Top 6 make it; 7th to 10th go to the play-in")
        case "basketball/wnba":
            StandingsFormat(level: 1, columns: winLoss, rankKey: "playoffseed", qualification: .top(8),
                            rule: "Top 8 make it, regardless of conference")
        case "soccer/usa.1":
            StandingsFormat(level: 2, columns: soccer, rankKey: "rank", qualification: .top(9),
                            rule: "Top 9 in each conference make it")
        case "football/college-football":
            StandingsFormat(level: 2, columns: college, rankKey: "playoffseed",
                            qualification: .committee(poll: "cfp", pollName: "CFP rankings", bracket: "tournament"),
                            rule: "12 teams: the Big Ten champion is in, the rest go by committee ranking")
        case "basketball/mens-college-basketball", "basketball/womens-college-basketball":
            StandingsFormat(level: 2, columns: college, rankKey: "playoffseed",
                            qualification: .committee(poll: "ap", pollName: "AP poll", bracket: nil),
                            rule: "NCAA Tournament: the Big Ten Tournament champion is in, the rest are picked by committee")
        default: // European leagues
            StandingsFormat(level: 2, columns: soccer, rankKey: "rank", qualification: .europeanPlaces,
                            rule: "No playoffs: top places reach European competitions, the bottom 3 go down")
        }
    }
}

extension Team {
    var standingsFormat: StandingsFormat { .forSport(espnSportPath) }

    var standingsURL: URL {
        URL(string: "https://site.api.espn.com/apis/v2/sports/\(espnSportPath)/standings?level=\(standingsFormat.level)")!
    }

    var rankingsURL: URL {
        URL(string: "https://site.api.espn.com/apis/site/v2/sports/\(espnSportPath)/rankings")!
    }
}
