import Foundation
import Observation

/// Loads every followed team's schedule and exposes what the UI shows.
@Observable
@MainActor
final class ScheduleModel {
    private(set) var gamesByTeam: [Team.ID: [Game]] = [:]
    private(set) var failedTeams: Set<Team.ID> = []
    private(set) var isLoading = false
    private(set) var lastUpdated: Date?

    private let service = ESPNService()

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let service = self.service
        var games: [Team.ID: [Game]] = [:]
        var failed: Set<Team.ID> = []

        await withTaskGroup(of: (Team.ID, [Game]?).self) { group in
            for team in Team.all {
                group.addTask {
                    (team.id, try? await service.upcomingGames(for: team, limit: 25))
                }
            }
            for await (teamID, result) in group {
                if let result { games[teamID] = result } else { failed.insert(teamID) }
            }
        }

        gamesByTeam = games
        failedTeams = failed
        lastUpdated = .now
    }

    /// Each team's next game in a region, soonest first.
    func nextGames(in region: Team.Region) -> [Game] {
        Team.all
            .filter { $0.region == region }
            .compactMap { gamesByTeam[$0.id]?.first }
            .sorted { $0.date < $1.date }
    }

    /// Every loaded game grouped by calendar day, soonest first.
    var gamesByDay: [(day: Date, games: [Game])] {
        let calendar = Calendar.current
        let all = gamesByTeam.values.joined().sorted { $0.date < $1.date }
        let grouped = Dictionary(grouping: all) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted().map { (day: $0, games: grouped[$0]!) }
    }

    /// Teams that loaded fine but have nothing scheduled (usually off-season).
    func idleTeams(in region: Team.Region) -> [Team] {
        Team.all.filter {
            $0.region == region && gamesByTeam[$0.id]?.isEmpty == true
        }
    }
}
