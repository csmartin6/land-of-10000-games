import Foundation
import Observation

/// Loads the world's games and applies the map's filters.
@Observable
@MainActor
final class WorldModel {
    var when: WorldWhen = .today { didSet { update() } }
    var sport: Sport? { didSet { update() } }
    var onlyMyApps = false { didSet { update() } }

    /// Games matching every filter, soonest first. Worked out when something changes,
    /// not on every move of the remote.
    private(set) var games: [WorldGame] = []
    /// How many games each sport has, before choosing a sport.
    private(set) var counts: [Sport: Int] = [:]

    private(set) var isLoading = false
    /// Leagues that couldn't be loaded for the current choice of days.
    private(set) var failures: [String] = []
    /// Games that are on but couldn't be put on the map.
    private(set) var unplaced = 0

    private struct Day {
        var games: [String: WorldGame] = [:]
        var loaded: Date?
        var failures: [String] = []
        var unplaced = 0
    }

    private var days: [Date: Day] = [:]
    private let service = WorldService()

    /// Applies the filters. Also call after changing `MyApps`.
    func update() {
        let apps = MyApps.shared
        let period = when.period()
        var matching: [String: WorldGame] = [:]
        for day in days.values {
            for (id, game) in day.games where matching[id] == nil {
                let isOn = when == .live ? game.isLive : game.overlaps(period)
                if isOn && (!onlyMyApps || game.watchApps.contains(where: apps.has)) { matching[id] = game }
            }
        }
        counts = Dictionary(grouping: matching.values, by: \.sport).mapValues(\.count)
        let chosen = matching.values.filter { sport == nil || $0.sport == sport }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        if chosen != games { games = chosen }
    }

    /// Loads whatever days are needed. Run from `.task(id:)`, so changing the filter cancels it.
    func load() async {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let wanted = when.dayOffsets(hour: calendar.component(.hour, from: Date())).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        isLoading = true
        defer { if !Task.isCancelled { isLoading = false } }
        for day in wanted {
            guard !Task.isCancelled else { return }
            // Today's scores move; other days rarely change.
            let maxAge: TimeInterval = day == today ? 150 : 1800
            if let loaded = days[day]?.loaded, Date().timeIntervalSince(loaded) < maxAge { continue }
            await load(day)
        }
        failures = Array(Set(wanted.flatMap { days[$0]?.failures ?? [] })).sorted()
        unplaced = wanted.map { days[$0]?.unplaced ?? 0 }.reduce(0, +)
    }

    private func load(_ day: Date) async {
        let fresh = Collector()
        let failures = await service.games(on: day) { games in
            let placed = await PlaceFinder.shared.placing(games, thorough: false)
            await fresh.add(all: games, placed: placed)
            await self.show(placed, on: day)
        }
        guard !Task.isCancelled else { return }
        // Replace the day, so finished games disappear, unless something failed to load.
        let (placed, missing) = await fresh.result
        if failures.isEmpty { days[day, default: Day()].games = placed; update() }
        days[day, default: Day()].failures = failures
        days[day, default: Day()].loaded = Date()

        let found = await PlaceFinder.shared.placing(missing, thorough: true)
        show(found, on: day)
        days[day, default: Day()].unplaced = missing.count - found.count
    }

    private func show(_ games: [WorldGame], on day: Date) {
        for game in games { days[day, default: Day()].games[game.id] = game }
        update()
    }

    private actor Collector {
        private var placed: [String: WorldGame] = [:]
        private var missing: [WorldGame] = []

        func add(all: [WorldGame], placed new: [WorldGame]) {
            for game in new { placed[game.id] = game }
            missing += all.filter { placed[$0.id] == nil }
        }

        var result: ([String: WorldGame], [WorldGame]) { (placed, missing) }
    }
}
