import Foundation

/// A team the app follows, plus where to find its schedule on ESPN.
struct Team: Identifiable, Hashable {
    enum Region: String, CaseIterable {
        case minnesota = "Minnesota"
        case illinois = "Illinois"
        case europe = "European Soccer"
    }

    /// Unique key for this team + sport (e.g. "illini-mbb").
    let id: String
    let name: String
    /// Short sport/league label shown on cards, e.g. "NFL" or "Men's Basketball".
    let sport: String
    let region: Region
    /// ESPN API path segment for the main league, e.g. "football/nfl".
    let espnSportPath: String
    /// ESPN team identifier (abbreviation or numeric ID).
    let espnTeamID: String
    /// Other competitions to pull games from (cups, Europe), e.g. "soccer/uefa.champions".
    var extraCompetitions: [String] = []
    /// MLB Stats API team ID, for opening games in the MLB app.
    var mlbTeamID: Int? = nil
    /// Where the team's local (non-national) games stream. Used only as a last resort:
    /// national broadcasts are exclusive, and games listing only the opponent's local
    /// channel fall back to it.
    var localApp: StreamingApp? = nil

    /// SF Symbol for the sport.
    var sportSymbol: String {
        switch espnSportPath.split(separator: "/").first {
        case "football": "football.fill"
        case "basketball": "basketball.fill"
        case "hockey": "hockey.puck.fill"
        case "baseball": "baseball.fill"
        case "soccer": "soccerball"
        default: "sportscourt"
        }
    }

    func scheduleURL(for sportPath: String) -> URL {
        // Soccer schedules return past results unless asked for fixtures.
        let fixtures = sportPath.hasPrefix("soccer/") ? "?fixture=true" : ""
        return URL(string: "https://site.api.espn.com/apis/site/v2/sports/\(sportPath)/teams/\(espnTeamID)/schedule\(fixtures)")!
    }
}

extension Team {
    /// European cup competitions every followed club is checked against.
    private static let europe = ["soccer/uefa.champions", "soccer/uefa.europa", "soccer/uefa.europa.conf"]

    static let all: [Team] = [
        Team(id: "vikings", name: "Vikings", sport: "NFL", region: .minnesota,
             espnSportPath: "football/nfl", espnTeamID: "min"),
        Team(id: "twins", name: "Twins", sport: "MLB", region: .minnesota,
             espnSportPath: "baseball/mlb", espnTeamID: "min", mlbTeamID: 142, localApp: .mlb),
        Team(id: "timberwolves", name: "Timberwolves", sport: "NBA", region: .minnesota,
             espnSportPath: "basketball/nba", espnTeamID: "min", localApp: .dazn),
        Team(id: "wild", name: "Wild", sport: "NHL", region: .minnesota,
             espnSportPath: "hockey/nhl", espnTeamID: "min", localApp: .primeVideo),
        Team(id: "lynx", name: "Lynx", sport: "WNBA", region: .minnesota,
             espnSportPath: "basketball/wnba", espnTeamID: "min"),
        Team(id: "united", name: "Minnesota United", sport: "MLS", region: .minnesota,
             espnSportPath: "soccer/usa.1", espnTeamID: "17362",
             extraCompetitions: ["soccer/usa.open", "soccer/concacaf.champions", "soccer/concacaf.leagues.cup"]),

        Team(id: "illini-fb", name: "Illini", sport: "Football", region: .illinois,
             espnSportPath: "football/college-football", espnTeamID: "356"),
        Team(id: "illini-mbb", name: "Illini", sport: "Men's Basketball", region: .illinois,
             espnSportPath: "basketball/mens-college-basketball", espnTeamID: "356"),
        Team(id: "illini-wbb", name: "Illini", sport: "Women's Basketball", region: .illinois,
             espnSportPath: "basketball/womens-college-basketball", espnTeamID: "356"),

        Team(id: "everton", name: "Everton", sport: "Premier League", region: .europe,
             espnSportPath: "soccer/eng.1", espnTeamID: "368",
             extraCompetitions: ["soccer/eng.fa", "soccer/eng.league_cup"] + europe),
        Team(id: "milan", name: "AC Milan", sport: "Serie A", region: .europe,
             espnSportPath: "soccer/ita.1", espnTeamID: "103",
             extraCompetitions: ["soccer/ita.coppa_italia"] + europe),
        Team(id: "barcelona", name: "Barcelona", sport: "LALIGA", region: .europe,
             espnSportPath: "soccer/esp.1", espnTeamID: "83",
             extraCompetitions: ["soccer/esp.copa_del_rey", "soccer/esp.super_cup"] + europe),
    ]
}
