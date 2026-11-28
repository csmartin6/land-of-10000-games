import Foundation
import Observation

/// Loads every followed team's schedule and standings and exposes what the UI shows.
@Observable
@MainActor
final class ScheduleModel {
    private(set) var gamesByTeam: [Team.ID: [Game]] = [:]
    private(set) var standingsByTeam: [Team.ID: Standings] = [:]
    private(set) var failedTeams: Set<Team.ID> = []
    private(set) var isLoading = false
    private(set) var lastUpdated: Date?

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        async let games = Self.loadGames()
        async let standings = Self.loadStandings()
        let (loadedGames, failed) = await games
        let loadedStandings = await standings

        gamesByTeam = loadedGames
        failedTeams = failed
        // Keep previous standings for any league that failed this time.
        standingsByTeam.merge(loadedStandings) { _, new in new }
        lastUpdated = .now
    }

    private nonisolated static func loadGames() async -> ([Team.ID: [Game]], Set<Team.ID>) {
        let service = ESPNService()
        var games: [Team.ID: [Game]] = [:]
        var failed: Set<Team.ID> = []
        await withTaskGroup(of: (Team.ID, [Game]?).self) { group in
            for team in Team.all {
                group.addTask { (team.id, try? await service.upcomingGames(for: team, limit: 25)) }
            }
            for await (teamID, result) in group {
                if let result { games[teamID] = result } else { failed.insert(teamID) }
            }
        }
        return (games, failed)
    }

    private nonisolated static func loadStandings() async -> [Team.ID: Standings] {
        let service = StandingsService()
        var standings: [Team.ID: Standings] = [:]
        await withTaskGroup(of: (Team.ID, Standings?).self) { group in
            for team in Team.all {
                group.addTask { (team.id, (try? await service.standings(for: team)) ?? nil) }
            }
            for await (teamID, result) in group {
                if let result { standings[teamID] = result }
            }
        }
        return standings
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

    func isIdle(_ team: Team) -> Bool {
        gamesByTeam[team.id]?.isEmpty == true
    }
}
