import Foundation
import Observation

/// The streaming apps you have, for the map's "My apps" filter. Remembered on this device.
@Observable
@MainActor
final class MyApps {
    static let shared = MyApps()

    private static let key = "myApps.v1"
    /// Until changed in the app. MLB, NBA, NFL and YouTube TV start off.
    private static let defaults: [StreamingApp] = [
        .espn, .foxOne, .peacock, .paramountPlus, .hboMax, .primeVideo, .dazn, .netflix, .appleTV, .rugbyPass, .willow,
    ]

    private(set) var ids: Set<String>

    init() {
        ids = Set(UserDefaults.standard.stringArray(forKey: Self.key) ?? Self.defaults.map(\.id))
    }

    func has(_ app: StreamingApp) -> Bool { ids.contains(app.id) }

    func set(_ app: StreamingApp, owned: Bool) {
        if owned { ids.insert(app.id) } else { ids.remove(app.id) }
        UserDefaults.standard.set(ids.sorted(), forKey: Self.key)
    }
}
