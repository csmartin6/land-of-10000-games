import Foundation

/// Fetches division/conference standings from ESPN's public (unofficial) API.
struct StandingsService {
    var session: URLSession = .shared

    func standings(for team: Team) async throws -> Standings? {
        let (data, response) = try await session.data(from: team.standingsURL)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let root = try JSONDecoder().decode(StandingsNode.self, from: data)
        guard let group = root.group(containing: team) else { return nil }

        let format = team.standingsFormat
        var entries = group.standings?.entries ?? []
        if let key = format.sortKey {
            // Stable sort, highest first; unparseable values sink to the bottom.
            entries = entries.enumerated().sorted { a, b in
                let va = a.element.number(key) ?? -.infinity, vb = b.element.number(key) ?? -.infinity
                return va != vb ? va > vb : a.offset < b.offset
            }.map(\.element)
        }

        let rows = entries.map { entry in
            Standings.Row(
                id: entry.team.id,
                name: entry.team.shortDisplayName ?? entry.team.displayName,
                logo: entry.team.logos?.first.flatMap { URL(string: $0.href) },
                values: format.columns.map { entry.value(for: $0) },
                isFollowed: entry.team.matches(team)
            )
        }
        return Standings(team: team, groupName: group.name ?? "", columns: format.columns.map(\.header), rows: rows)
    }
}

// MARK: - ESPN JSON

private struct StandingsNode: Decodable {
    let name: String?
    let children: [StandingsNode]?
    let standings: Table?

    struct Table: Decodable { let entries: [Entry]? }

    /// The deepest group whose table includes the team.
    func group(containing team: Team) -> StandingsNode? {
        for child in children ?? [] {
            if let found = child.group(containing: team) { return found }
        }
        return standings?.entries?.contains { $0.team.matches(team) } == true ? self : nil
    }
}

private struct Entry: Decodable {
    let team: EntryTeam
    let stats: [Stat]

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
    private func stat(_ key: String) -> Stat? {
        stats.first { $0.type == key } ?? stats.first { $0.name == key }
    }

    func number(_ key: String) -> Double? {
        guard let s = stat(key) else { return nil }
        return s.value ?? s.displayValue.flatMap(Double.init)
    }

    func value(for column: StandingsFormat.Column) -> String {
        switch column {
        case .stat(_, let key):
            return stat(key)?.displayValue ?? "–"
        case .record(_, let wins, let losses):
            guard let w = number(wins), let l = number(losses) else { return "–" }
            return "\(Int(w))-\(Int(l))"
        }
    }
}
