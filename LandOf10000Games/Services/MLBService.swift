import Foundation

/// Looks up MLB's own game IDs ("gamePk") so the MLB app can open a specific game.
/// Uses MLB's public Stats API (statsapi.mlb.com).
struct MLBService {
    var session: URLSession = .shared

    /// Fills in `mlbGamePk` on each game by matching start times against MLB's schedule.
    func attachGameIDs(to games: [Game], mlbTeamID: Int) async throws -> [Game] {
        guard let first = games.map(\.date).min(), let last = games.map(\.date).max() else { return games }
        let day: TimeInterval = 86_400
        let schedule = try await schedule(teamID: mlbTeamID, from: first - day, to: last + day)

        return games.map { game in
            // Closest MLB start time within 12 hours (ESPN sometimes uses placeholder times).
            let match = schedule
                .map { (pk: $0.pk, gap: abs($0.date.timeIntervalSince(game.date))) }
                .filter { $0.gap < 12 * 3600 }
                .min { $0.gap < $1.gap }
            var game = game
            game.mlbGamePk = match?.pk
            return game
        }
    }

    private func schedule(teamID: Int, from: Date, to: Date) async throws -> [(pk: Int, date: Date)] {
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = TimeZone(identifier: "UTC")
        day.dateFormat = "yyyy-MM-dd"
        var components = URLComponents(string: "https://statsapi.mlb.com/api/v1/schedule")!
        components.queryItems = [
            URLQueryItem(name: "sportId", value: "1"),
            URLQueryItem(name: "teamId", value: String(teamID)),
            URLQueryItem(name: "startDate", value: day.string(from: from)),
            URLQueryItem(name: "endDate", value: day.string(from: to)),
        ]
        let (data, response) = try await session.data(from: components.url!)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        let iso = ISO8601DateFormatter()
        return try JSONDecoder().decode(ScheduleResponse.self, from: data).dates
            .flatMap(\.games)
            .compactMap { game in iso.date(from: game.gameDate).map { (pk: game.gamePk, date: $0) } }
    }
}

private struct ScheduleResponse: Decodable {
    let dates: [Day]
    struct Day: Decodable { let games: [Game] }
    struct Game: Decodable {
        let gamePk: Int
        let gameDate: String
    }
}
