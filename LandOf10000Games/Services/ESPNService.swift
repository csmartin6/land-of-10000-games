import Foundation

/// Fetches team schedules from ESPN's public (unofficial) site API.
struct ESPNService {
    var session: URLSession = .shared

    /// Upcoming and live games for a team across all its competitions, soonest first.
    /// The main league must load; extra competitions (cups, Europe) are best-effort.
    func upcomingGames(for team: Team, limit: Int = 5) async throws -> [Game] {
        var games = try await games(from: team.scheduleURL(for: team.espnSportPath), team: team)
        for path in team.extraCompetitions {
            if let more = try? await self.games(from: team.scheduleURL(for: path), team: team) {
                games += more
            }
        }
        var seen = Set<String>()
        let unique = games.filter { seen.insert($0.id).inserted }.sorted { $0.date < $1.date }
        var upcoming = Array(unique.prefix(limit))
        if let mlbTeamID = team.mlbTeamID,
           let withIDs = try? await MLBService(session: session).attachGameIDs(to: upcoming, mlbTeamID: mlbTeamID) {
            upcoming = withIDs
        }
        return upcoming
    }

    private func games(from url: URL, team: Team) async throws -> [Game] {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let schedule = try JSONDecoder().decode(ScheduleResponse.self, from: data)
        let ourTeamID = schedule.team?.id
        return schedule.events.compactMap { Self.game(from: $0, team: team, ourTeamID: ourTeamID) }
    }

    private static func game(from event: Event, team: Team, ourTeamID: String?) -> Game? {
        guard let competition = event.competitions.first,
              let state = competition.status?.type.state,
              state == "pre" || state == "in",
              let date = parseDate(event.date)
        else { return nil }

        let us = competition.competitors.first { $0.team.id == ourTeamID }
        let them = competition.competitors.first { $0.team.id != ourTeamID }

        let links = event.links ?? []
        let webLink = links.first { $0.rel.contains("summary") && $0.rel.contains("desktop") }?.href
        let appLink = links.first { $0.rel.contains("app") }?.href

        // ESPN's broadcast "market" (Home/Away) isn't reliable — e.g. the Wild's own feed
        // is tagged "Home" for road games — so keep every TV/streaming listing.
        let isHome = us?.homeAway == "home"
        let relevant = (competition.broadcasts ?? []).filter { $0.type?.shortName != "Radio" }
        var networks: [String] = []
        for name in relevant.compactMap(\.media?.shortName) where !networks.contains(name) {
            networks.append(name)
        }

        return Game(
            id: "\(team.id)-\(event.id)",
            team: team,
            opponent: them?.team.displayName ?? event.name,
            opponentLogo: them?.team.logos?.first.flatMap { URL(string: $0.href) },
            teamLogo: us?.team.logos?.first.flatMap { URL(string: $0.href) },
            competition: event.league?.abbreviation ?? event.league?.name,
            isHome: isHome,
            date: date,
            isLive: state == "in",
            networks: networks,
            webLink: webLink.flatMap(URL.init(string:)),
            appLink: appLink.flatMap(URL.init(string:))
        )
    }

    /// ESPN dates usually omit seconds ("2026-11-29T18:00Z"), which ISO8601DateFormatter rejects.
    private static func parseDate(_ string: String) -> Date? {
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: string) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mmX"
        return formatter.date(from: string)
    }
}

// MARK: - ESPN JSON (only the fields we use)

private struct ScheduleResponse: Decodable {
    let team: TeamRef?
    let events: [Event]

    struct TeamRef: Decodable { let id: String }
}

private struct Event: Decodable {
    let id: String
    let date: String
    let name: String
    let links: [Link]?
    let competitions: [Competition]
    let league: League?

    struct League: Decodable {
        let name: String?
        let abbreviation: String?
    }

    struct Link: Decodable {
        let rel: [String]
        let href: String
    }
}

private struct Competition: Decodable {
    let status: Status?
    let competitors: [Competitor]
    let broadcasts: [Broadcast]?

    struct Status: Decodable {
        let type: StatusType
        struct StatusType: Decodable { let state: String }
    }

    struct Competitor: Decodable {
        let homeAway: String
        let team: CompetitorTeam

        struct CompetitorTeam: Decodable {
            let id: String
            let displayName: String
            let logos: [Logo]?
            struct Logo: Decodable { let href: String }
        }
    }

    struct Broadcast: Decodable {
        let type: Kind?
        let media: Media?
        struct Kind: Decodable { let shortName: String? }
        struct Media: Decodable { let shortName: String? }
    }
}
