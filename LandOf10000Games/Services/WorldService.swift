import Foundation

/// Finds games around the world from ESPN's public (unofficial) scoreboards.
///
/// ESPN refuses clients that ask too fast, so each league is only requested in its
/// season, a few at a time, and one day per request (it doesn't accept date ranges).
struct WorldService: Sendable {
    struct Feed: Hashable, Sendable {
        enum Kind: Sendable { case scoreboard, rugby, cricket, tennis }
        let sport: Sport
        let path: String
        var query = ""
        var label = ""
        /// Months (1–12) it can have games in.
        var months: [Int] = Array(1...12)
        var kind = Kind.scoreboard
    }

    static let feeds: [Feed] = [
        Feed(sport: .soccer, path: "soccer/all", query: "&limit=500"),
        Feed(sport: .football, path: "football/nfl", label: "NFL", months: [1, 2, 8, 9, 10, 11, 12]),
        Feed(sport: .football, path: "football/college-football", query: "&groups=80&limit=300", label: "College Football", months: [1, 8, 9, 10, 11, 12]),
        Feed(sport: .football, path: "football/cfl", label: "CFL", months: [5, 6, 7, 8, 9, 10, 11]),
        Feed(sport: .football, path: "football/ufl", label: "UFL", months: [3, 4, 5, 6]),
        Feed(sport: .basketball, path: "basketball/nba", label: "NBA", months: [1, 2, 3, 4, 5, 6, 10, 11, 12]),
        Feed(sport: .basketball, path: "basketball/wnba", label: "WNBA", months: [5, 6, 7, 8, 9, 10]),
        Feed(sport: .basketball, path: "basketball/mens-college-basketball", query: "&groups=50&limit=400", label: "Men's College", months: [1, 2, 3, 4, 11, 12]),
        Feed(sport: .basketball, path: "basketball/womens-college-basketball", query: "&groups=50&limit=400", label: "Women's College", months: [1, 2, 3, 4, 11, 12]),
        Feed(sport: .hockey, path: "hockey/nhl", label: "NHL", months: [1, 2, 3, 4, 5, 6, 9, 10, 11, 12]),
        Feed(sport: .hockey, path: "hockey/mens-college-hockey", label: "College Hockey", months: [1, 2, 3, 4, 10, 11, 12]),
        Feed(sport: .baseball, path: "baseball/mlb", label: "MLB", months: [2, 3, 4, 5, 6, 7, 8, 9, 10, 11]),
        Feed(sport: .rugby, path: "rugby", kind: .rugby),
        Feed(sport: .cricket, path: "cricket", kind: .cricket),
        Feed(sport: .tennis, path: "tennis", kind: .tennis),
        Feed(sport: .fighting, path: "mma/ufc", label: "UFC"),
        Feed(sport: .fighting, path: "mma/pfl", label: "PFL"),
        Feed(sport: .racing, path: "racing/f1", label: "Formula 1", months: [3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
    ]

    private static let atOnce = 3

    /// A day's games, delivered league by league as they arrive. Returns the leagues that failed.
    func games(on day: Date, deliver: @Sendable ([WorldGame]) async -> Void) async -> [String] {
        let month = Calendar.current.component(.month, from: day)
        let feeds = Self.feeds.filter { $0.months.contains(month) }
        return await withTaskGroup(of: (Feed, [WorldGame]?).self) { group in
            var waiting = feeds[...]
            var failures: [String] = []
            for _ in 0..<Self.atOnce {
                if let feed = waiting.popFirst() { group.addTask { (feed, try? await load(feed, day: day)) } }
            }
            while let (feed, result) = await group.next() {
                if let result { if !result.isEmpty { await deliver(result) } } else { failures.append(feed.label.isEmpty ? feed.sport.rawValue : feed.label) }
                if !Task.isCancelled, let feed = waiting.popFirst() {
                    group.addTask { (feed, try? await load(feed, day: day)) }
                }
            }
            return failures
        }
    }

    private func load(_ feed: Feed, day: Date) async throws -> [WorldGame] {
        let date = Self.dayString(day)
        switch feed.kind {
        case .scoreboard:
            return try await scoreboard(feed, date: date)
        case .rugby:
            // The overview says which competitions play that day; their scoreboards say where.
            let overview: Overview = try await get("https://site.web.api.espn.com/apis/v2/scoreboard/header?region=us&lang=en&sport=rugby&dates=\(date)")
            var games: [WorldGame] = []
            for league in overview.leagues where !(league.events ?? []).isEmpty {
                guard let id = league.slug ?? league.id else { continue }
                games += try await scoreboard(Feed(sport: .rugby, path: "rugby/\(id)", label: league.name), date: date)
            }
            return games
        case .cricket, .tennis:
            let overview: Overview = try await get("https://site.web.api.espn.com/apis/v2/scoreboard/header?region=us&lang=en&sport=\(feed.path)&dates=\(date)")
            return feed.kind == .cricket ? cricket(overview) : tennis(overview)
        }
    }

    // MARK: - Scoreboards

    private func scoreboard(_ feed: Feed, date: String) async throws -> [WorldGame] {
        let board: Scoreboard = try await get("https://site.api.espn.com/apis/site/v2/sports/\(feed.path)/scoreboard?dates=\(date)\(feed.query)")
        return board.events.compactMap { event in
            guard let start = Self.date(event.date), let state = event.status?.type, state.state != "post",
                  state.name != "STATUS_POSTPONED", state.name != "STATUS_CANCELED" else { return nil }
            // Fight cards and race weekends are one event made of many contests.
            let isCard = feed.sport == .fighting || feed.sport == .racing
            let contest = event.competitions?.first
            let address = event.circuit?.address ?? contest?.venue?.address
            let sides = isCard ? [] : (contest?.competitors ?? []).sorted { ($0.homeAway ?? "") > ($1.homeAway ?? "") }.compactMap { side in
                side.team.map { WorldGame.Side(name: $0.shortDisplayName ?? $0.displayName ?? "", logo: $0.logo.flatMap(URL.init(string:))) }
            }
            let contestCount = isCard ? (event.competitions ?? []) : [contest].compactMap { $0 }
            var networks: [String] = []
            for name in contestCount.flatMap({ $0.broadcasts ?? [] }).flatMap({ $0.names ?? [] }) where !networks.contains(name) { networks.append(name) }
            return WorldGame(
                id: "\(feed.path)-\(event.id)", sport: feed.sport,
                competition: feed.label.isEmpty ? (contest?.altGameNote ?? "Soccer") : feed.label,
                title: sides.count == 2 ? "\(sides[0].name) vs \(sides[1].name)" : event.name, sides: sides,
                start: start, end: event.endDate.flatMap(Self.date) ?? start,
                isLive: state.state == "in", liveDetail: state.shortDetail ?? "",
                place: Self.corrected(.init(venue: contest?.venue?.fullName ?? event.circuit?.fullName ?? "", city: address?.city ?? "",
                                            state: address?.state ?? "", country: address?.country ?? "")),
                networks: networks, webLink: event.links?.first.flatMap { URL(string: $0.href) }
            )
        }
    }

    // MARK: - Overviews

    private func cricket(_ overview: Overview) -> [WorldGame] {
        overview.leagues.flatMap { league in
            (league.events ?? []).compactMap { event -> WorldGame? in
                guard event.status != "post", let start = Self.date(event.date), let location = event.location else { return nil }
                // "The Wanderers Stadium, Johannesburg"
                let parts = location.components(separatedBy: ", ")
                let lastsDays = ["Test", "First-class"].contains { (event.eventClass?.generalClassCard ?? "").contains($0) }
                let paused = ["Stumps", "Match delayed"].contains(event.fullStatus?.type?.description ?? "")
                return overviewGame(event, sport: .cricket, competition: league.name, start: start,
                                    end: lastsDays ? (event.endDate.flatMap(Self.date) ?? start) : start, isLive: event.status == "in" && !paused,
                                    place: .init(venue: parts[0], city: parts.count > 1 ? parts[parts.count - 1] : ""))
            }
        }
    }

    /// One entry per tournament rather than per match.
    private func tennis(_ overview: Overview) -> [WorldGame] {
        overview.leagues.compactMap { league -> [WorldGame]? in
            let open = (league.events ?? []).filter { $0.status != "post" && $0.location != nil }
            return Dictionary(grouping: open) { $0.name ?? "Tennis" }.compactMap { name, matches -> WorldGame? in
                guard let first = matches.min(by: { $0.date < $1.date }), let start = Self.date(first.date) else { return nil }
                let parts = (first.location ?? "").components(separatedBy: ", ")
                return WorldGame(id: "tennis-\(name)", sport: .tennis, competition: league.name, title: name, sides: [], start: start, end: start,
                                 isLive: matches.contains { $0.status == "in" }, liveDetail: "In play",
                                 place: .init(city: parts[0], country: parts.count > 1 ? parts[parts.count - 1] : ""),
                                 networks: Array(Set(matches.flatMap(\.networks))).sorted(), webLink: first.link.flatMap(URL.init(string:)))
            }
        }.flatMap { $0 }
    }

    private func overviewGame(_ event: Overview.Event, sport: Sport, competition: String, start: Date, end: Date, isLive: Bool, place: WorldGame.Place) -> WorldGame {
        let sides = (event.competitors ?? []).map { WorldGame.Side(name: $0.displayName ?? "", logo: $0.logo.flatMap(URL.init(string:))) }
        return WorldGame(id: "\(sport.rawValue)-\(event.id)", sport: sport, competition: competition,
                         title: sides.count == 2 ? "\(sides[0].name) vs \(sides[1].name)" : (event.name ?? competition), sides: sides,
                         start: start, end: end, isLive: isLive, liveDetail: event.fullStatus?.summary ?? event.summary ?? "", place: place,
                         networks: event.networks, webLink: event.link.flatMap(URL.init(string:)))
    }

    // MARK: - Helpers

    private func get<T: Decodable>(_ address: String) async throws -> T {
        guard let url = URL(string: address) else { throw URLError(.badURL) }
        let (data, response) = try await URLSession.shared.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    /// Fixes places ESPN gets wrong.
    private static func corrected(_ place: WorldGame.Place) -> WorldGame.Place {
        // Listed as Saint-Denis on Réunion, an island in the Indian Ocean, not the Paris suburb.
        place.venue == "Stade de France" ? .init(venue: place.venue, city: "Saint-Denis", state: "France") : place
    }

    private static func dayString(_ day: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d%02d%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// ESPN dates come with or without seconds: "2026-12-19T15:00Z", "2026-12-19T15:00:00Z".
    private static func date(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: .iso8601) { return date }
        return try? Date(text.replacingOccurrences(of: "Z", with: ":00Z"), strategy: .iso8601)
    }
}

// MARK: - ESPN JSON

private struct Scoreboard: Decodable {
    let events: [Event]

    struct Event: Decodable {
        let id: String
        let date: String
        let endDate: String?
        let name: String
        let status: Status?
        let competitions: [Contest]?
        let circuit: Venue?
        let links: [Link]?
    }
    struct Link: Decodable { let href: String }
    struct Status: Decodable {
        let type: Kind
        struct Kind: Decodable {
            let name: String?
            let state: String
            let shortDetail: String?
        }
    }
    struct Contest: Decodable {
        let venue: Venue?
        let altGameNote: String?
        let broadcasts: [Broadcast]?
        let competitors: [Competitor]?
    }
    struct Broadcast: Decodable { let names: [String]? }
    struct Venue: Decodable {
        let fullName: String?
        let address: Address?
    }
    struct Address: Decodable {
        let city: String?
        let state: String?
        let country: String?
    }
    struct Competitor: Decodable {
        let homeAway: String?
        let team: Team?
    }
    struct Team: Decodable {
        let displayName: String?
        let shortDisplayName: String?
        let logo: String?
    }
}

private struct Overview: Decodable {
    let sports: [SportEntry]?
    var leagues: [League] { (sports ?? []).flatMap { $0.leagues ?? [] } }

    struct SportEntry: Decodable { let leagues: [League]? }
    struct League: Decodable {
        let id: String?
        let slug: String?
        let name: String
        let events: [Event]?
    }
    struct Event: Decodable {
        let id: String
        let date: String
        let endDate: String?
        let name: String?
        let location: String?
        let status: String
        let summary: String?
        let link: String?
        let broadcasts: [Broadcast]?
        let competitors: [Competitor]?
        let fullStatus: FullStatus?
        let eventClass: EventClass?

        enum CodingKeys: String, CodingKey {
            case id, date, endDate, name, location, status, summary, link, broadcasts, competitors, fullStatus
            case eventClass = "class"
        }

        var networks: [String] { (broadcasts ?? []).compactMap(\.shortName) }
    }
    struct Broadcast: Decodable { let shortName: String? }
    struct Competitor: Decodable {
        let displayName: String?
        let logo: String?
    }
    struct FullStatus: Decodable {
        let summary: String?
        let type: Kind?
        struct Kind: Decodable { let description: String? }
    }
    struct EventClass: Decodable { let generalClassCard: String? }
}
