import Foundation

/// Fetches standings from ESPN's public (unofficial) API and works out who'd qualify.
struct StandingsService {
    var session: URLSession = .shared

    func standings(for team: Team) async throws -> Standings? {
        let format = team.standingsFormat
        let root: StandingsNode = try await get(team.standingsURL)
        // Outermost to innermost, e.g. [NFL, NFC, NFC North].
        guard let path = root.path(to: team), let group = path.last else { return nil }

        func ranked(_ node: StandingsNode) -> [Entry] {
            // Best first; ties keep ESPN's order and unranked teams go last.
            node.allEntries.enumerated().sorted { a, b in
                let ra = a.element.number(format.rankKey) ?? .infinity, rb = b.element.number(format.rankKey) ?? .infinity
                return ra != rb ? ra < rb : a.offset < b.offset
            }.map(\.element)
        }

        var tables = [(name: group.displayName(for: team), entries: ranked(group))]
        var outlooks: [String: Standings.Outlook] = [:]
        var status: String?

        switch format.qualification {
        case .top(let spots, let playIn):
            for (index, entry) in tables[0].entries.enumerated() where index < spots + playIn {
                outlooks[entry.team.id] = index < spots ? .qualifying : .playIn
            }

        case .divisions(let perDivision, let wildCards):
            guard path.count >= 2 else { break }
            let conference = path[path.count - 2]
            let everyone = ranked(conference)
            let automatic = Set((conference.children ?? []).flatMap { ranked($0).prefix(perDivision).map(\.team.id) })
            let wild = everyone.filter { !automatic.contains($0.team.id) }.prefix(wildCards).map(\.team.id)
            for id in automatic.union(wild) { outlooks[id] = .qualifying }
            tables.append((name: conference.displayName(for: team), entries: everyone))

        case .europeanPlaces:
            for entry in tables[0].entries {
                guard let note = entry.note?.description else { continue }
                outlooks[entry.team.id] = note.hasPrefix("Relegat") ? .relegation : .qualifying
                if entry.team.matches(team) { status = note.hasPrefix("Relegat") ? "In the relegation places" : "In a \(note) place" }
            }

        case .committee(let poll, let pollName, let bracket):
            // Best-effort: the table is still useful without the poll.
            if let rankings: Rankings = try? await get(team.rankingsURL) {
                let field = rankings.list(bracket)
                for spot in field { outlooks[spot.team.id] = .qualifying }
                if let spot = field.first(where: { $0.team.id == team.espnTeamID }) {
                    status = "In the playoff field · No. \(spot.current) seed"
                } else if let spot = rankings.list(poll).first(where: { $0.team.id == team.espnTeamID }) {
                    status = "No. \(spot.current) in the \(pollName)"
                } else if !rankings.list(poll).isEmpty {
                    status = "Not in the \(pollName)"
                }
            }
        }

        if status == nil, let us = tables[0].entries.first(where: { $0.team.matches(team) }) {
            status = Self.playoffStatus(of: us, outlook: outlooks[us.team.id] ?? .none, format: format)
        }

        return Standings(
            team: team, status: status, rule: format.rule, columns: format.columns.map(\.header),
            tables: tables.map { table in
                Standings.Table(name: table.name, rows: table.entries.map { entry in
                    Standings.Row(
                        id: entry.team.id,
                        name: entry.team.shortDisplayName ?? entry.team.displayName,
                        logo: entry.team.logos?.first.flatMap { URL(string: $0.href) },
                        values: format.columns.map { entry.stat($0.key)?.displayValue ?? "–" },
                        isFollowed: entry.team.matches(team),
                        outlook: outlooks[entry.team.id] ?? .none
                    )
                })
            }
        )
    }

    private static func playoffStatus(of entry: Entry, outlook: Standings.Outlook, format: StandingsFormat) -> String? {
        switch format.qualification {
        case .europeanPlaces: return "Outside the European places"
        case .committee: return nil
        case .top, .divisions: break
        }
        // ESPN's clinch code: "e" = eliminated, anything else = clinched something.
        if let code = entry.stat("clincher")?.displayValue, !code.isEmpty {
            return code == "e" ? "Missed the playoffs" : "Clinched a playoff spot"
        }
        switch outlook {
        case .qualifying: return "In playoff position"
        case .playIn: return "In play-in position"
        case .relegation, .none: return "Outside the playoff places"
        }
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - ESPN JSON

private struct Rankings: Decodable {
    let rankings: [List]

    struct List: Decodable {
        let type: String?
        let ranks: [Spot]?
    }
    struct Spot: Decodable {
        let current: Int
        let team: Ref
        struct Ref: Decodable { let id: String }
    }

    func list(_ type: String?) -> [Spot] {
        guard let type else { return [] }
        return rankings.first { $0.type == type }?.ranks ?? []
    }
}

private struct StandingsNode: Decodable {
    let name: String?
    let abbreviation: String?
    let children: [StandingsNode]?
    let standings: Table?

    struct Table: Decodable { let entries: [Entry]? }

    /// This group's teams, including those in subgroups.
    var allEntries: [Entry] {
        (standings?.entries ?? []) + (children ?? []).flatMap(\.allEntries)
    }

    /// Groups from this one down to the smallest containing the team.
    func path(to team: Team) -> [StandingsNode]? {
        for child in children ?? [] {
            if let path = child.path(to: team) { return [self] + path }
        }
        return standings?.entries?.contains { $0.team.matches(team) } == true ? [self] : nil
    }

    func displayName(for team: Team) -> String {
        // "National Football Conference" → "NFC"; "2026-27 LALIGA" → "LALIGA".
        if team.espnSportPath == "football/nfl", let abbreviation, abbreviation.count == 3 { return abbreviation }
        if team.region == .europe || team.espnSportPath == "basketball/wnba" { return team.sport }
        return name ?? team.sport
    }
}

private struct Entry: Decodable {
    let team: EntryTeam
    let stats: [Stat]
    let note: Note?

    struct Note: Decodable { let description: String? }

    struct EntryTeam: Decodable {
        let id: String
        let abbreviation: String?
        let displayName: String
        let shortDisplayName: String?
        let logos: [Logo]?
        struct Logo: Decodable { let href: String }

        /// Pro teams are configured by abbreviation ("min"), others by numeric ESPN ID.
        func matches(_ team: Team) -> Bool {
            id == team.espnTeamID || abbreviation?.lowercased() == team.espnTeamID.lowercased()
        }
    }

    struct Stat: Decodable {
        let name: String?
        let type: String?
        let displayValue: String?
        let value: Double?

        private enum CodingKeys: String, CodingKey { case name, type, displayValue, value }

        // Lenient: ESPN occasionally sends non-numeric `value`s.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            name = try? c.decode(String.self, forKey: .name)
            type = try? c.decode(String.self, forKey: .type)
            displayValue = try? c.decode(String.self, forKey: .displayValue)
            value = try? c.decode(Double.self, forKey: .value)
        }
    }

    /// Top-level stats come first; splits (home_, road_, …) follow, so take the first match.
    func stat(_ key: String) -> Stat? {
        stats.first { $0.type == key } ?? stats.first { $0.name == key }
    }

    func number(_ key: String) -> Double? {
        guard let s = stat(key) else { return nil }
        return s.value ?? s.displayValue.flatMap(Double.init)
    }
}
