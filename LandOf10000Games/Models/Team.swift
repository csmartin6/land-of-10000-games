import Foundation

/// A team the app follows, plus where to find its schedule on ESPN.
struct Team: Identifiable, Hashable {
    enum Region: String, CaseIterable {
        case minnesota = "Minnesota"
        case illinois = "Illinois"
    }

    /// Unique key for this team + sport (e.g. "illini-mbb").
    let id: String
    let name: String
    /// Short sport label shown on cards, e.g. "NFL" or "Men's Basketball".
    let sport: String
    let region: Region
    /// ESPN API path segment, e.g. "football/nfl".
    let espnSportPath: String
    /// ESPN team identifier (abbreviation or numeric ID).
    let espnTeamID: String

    var scheduleURL: URL {
        URL(string: "https://site.api.espn.com/apis/site/v2/sports/\(espnSportPath)/teams/\(espnTeamID)/schedule")!
    }
}

extension Team {
    static let all: [Team] = [
        Team(id: "vikings", name: "Vikings", sport: "NFL", region: .minnesota,
             espnSportPath: "football/nfl", espnTeamID: "min"),
        Team(id: "twins", name: "Twins", sport: "MLB", region: .minnesota,
             espnSportPath: "baseball/mlb", espnTeamID: "min"),
        Team(id: "timberwolves", name: "Timberwolves", sport: "NBA", region: .minnesota,
             espnSportPath: "basketball/nba", espnTeamID: "min"),
        Team(id: "wild", name: "Wild", sport: "NHL", region: .minnesota,
             espnSportPath: "hockey/nhl", espnTeamID: "min"),
        Team(id: "lynx", name: "Lynx", sport: "WNBA", region: .minnesota,
             espnSportPath: "basketball/wnba", espnTeamID: "min"),
        Team(id: "united", name: "Minnesota United", sport: "MLS", region: .minnesota,
             espnSportPath: "soccer/usa.1", espnTeamID: "17362"),

        Team(id: "illini-fb", name: "Illini", sport: "Football", region: .illinois,
             espnSportPath: "football/college-football", espnTeamID: "356"),
        Team(id: "illini-mbb", name: "Illini", sport: "Men's Basketball", region: .illinois,
             espnSportPath: "basketball/mens-college-basketball", espnTeamID: "356"),
        Team(id: "illini-wbb", name: "Illini", sport: "Women's Basketball", region: .illinois,
             espnSportPath: "basketball/womens-college-basketball", espnTeamID: "356"),
    ]
}
