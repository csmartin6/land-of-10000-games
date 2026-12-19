import CoreLocation
import SwiftUI

enum Sport: String, CaseIterable, Identifiable, Sendable {
    case soccer = "Soccer", football = "Football", basketball = "Basketball", hockey = "Hockey", baseball = "Baseball"
    case rugby = "Rugby", cricket = "Cricket", tennis = "Tennis", fighting = "MMA", racing = "Racing"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .soccer: "soccerball"
        case .football: "football.fill"
        case .basketball: "basketball.fill"
        case .hockey: "hockey.puck.fill"
        case .baseball: "baseball.fill"
        case .rugby: "figure.rugby"
        case .cricket: "cricket.ball.fill"
        case .tennis: "tennisball.fill"
        case .fighting: "figure.martial.arts"
        case .racing: "flag.checkered"
        }
    }

    var color: Color {
        switch self {
        case .soccer: .green
        case .football: .brown
        case .basketball: .orange
        case .hockey: .cyan
        case .baseball: .red
        case .rugby: .indigo
        case .cricket: .teal
        case .tennis: Color(red: 0.6, green: 0.7, blue: 0.1)
        case .fighting: .pink
        case .racing: .gray
        }
    }
}

/// When a game is on.
enum WorldWhen: String, CaseIterable, Identifiable, Sendable {
    case live = "Live now", today = "Today", tomorrow = "Tomorrow", week = "This week"
    var id: String { rawValue }

    /// Days to load, as offsets from today.
    func dayOffsets(hour: Int) -> [Int] {
        switch self {
        // Late games from "yesterday" can still be on after midnight.
        case .live: hour < 5 ? [0, -1] : [0]
        case .today: [0]
        case .tomorrow: [1]
        case .week: Array(0...6)
        }
    }

    /// The time covered, in whole days here.
    func period(now: Date = Date(), calendar: Calendar = .current) -> Range<Date> {
        let today = calendar.startOfDay(for: now)
        let offsets = dayOffsets(hour: 12)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
        return day(offsets.min() ?? 0)..<day((offsets.max() ?? 0) + 1)
    }
}

/// A game, match or event somewhere in the world.
struct WorldGame: Identifiable, Hashable, Sendable {
    struct Side: Hashable, Sendable {
        let name: String
        let logo: URL?
    }

    /// Where it's played, as ESPN describes it.
    struct Place: Hashable, Sendable {
        var venue = ""
        var city = ""
        /// US state or Canadian province code, or (for rugby) the country.
        var state = ""
        var country = ""

        var label: String {
            let area = [state, country].filter { !$0.isEmpty && $0 != "USA" }
            return ([city.isEmpty ? venue : city] + area).filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }

    let id: String
    let sport: Sport
    /// "Premier League", "Coupe de France, Round of 64", …
    let competition: String
    let title: String
    let sides: [Side]
    let start: Date
    /// Later than `start` for events lasting days, such as Test matches.
    let end: Date
    let isLive: Bool
    /// Score or clock while live, e.g. "62'" or "Q3 4:12".
    let liveDetail: String
    let place: Place
    let networks: [String]
    let webLink: URL?
    /// Filled in once the place is found.
    var latitude = 0.0
    var longitude = 0.0

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }

    /// Whether any of it falls within a stretch of time.
    func overlaps(_ period: Range<Date>) -> Bool {
        start < period.upperBound && max(end, start) >= period.lowerBound
    }

    /// Apps showing it, from the listed US channels.
    var listedApps: [StreamingApp] { StreamingApp.apps(forNetworks: networks) }

    /// ESPN lists no US channel for rugby or cricket, so go by who holds the rights.
    var usualApp: StreamingApp? {
        guard networks.isEmpty else { return nil }
        let name = " " + competition.lowercased() + " "
        func has(_ words: [String]) -> Bool { words.contains { name.contains($0) } }
        switch sport {
        case .rugby:
            return has(["nations championship", "international test", "svns", "sevens"]) ? .rugbyPass : nil
        case .cricket:
            // Second-string, youth and qualifying cricket isn't reliably shown.
            if has([" lions ", " a ", " a women ", "under-19", "emerging", "qualifier", "sub-regional"]) { return nil }
            if has(["tour of new zealand", "tour of west indies"]) { return .espn }
            return has(["tour of ", " icc ", "big bash", "pakistan super league", "indian premier league", "caribbean premier league",
                        "lanka premier league", "bangladesh premier league", "nepal premier league", "international league t20",
                        "major league cricket", "minor league cricket"]) ? .willow : nil
        default: return nil
        }
    }

    var watchApps: [StreamingApp] { listedApps.isEmpty ? [usualApp].compactMap { $0 } : listedApps }

    var watchText: String? {
        if !listedApps.isEmpty { return "Watch on " + listedApps.map(\.name).joined(separator: " or ") }
        if let usualApp { return "Usually on \(usualApp.name)" }
        return networks.isEmpty ? nil : networks.prefix(3).joined(separator: " · ")
    }
}
