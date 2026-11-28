import Foundation

/// A streaming app a game can be watched in, and the ways we try to open it.
///
/// Streaming services don't publish their URL schemes, so each app lists the
/// schemes it's known to have used; they're tried in order until one opens.
/// After that, iPhone/iPad fall back to the service's website (which opens
/// the app via universal links if installed) and Apple TV falls back to the
/// app's App Store page, which has an Open button when it's installed.
struct StreamingApp: Identifiable, Hashable {
    let id: String
    let name: String
    let urlSchemes: [String]
    let website: String
    let appStoreID: Int

    var appStoreURL: URL { URL(string: "https://apps.apple.com/us/app/id\(appStoreID)")! }

    /// URLs to try, in order. `preferred` (e.g. a game-specific deep link) goes first.
    func candidateURLs(preferred: [URL] = []) -> [URL] {
        var urls = preferred + urlSchemes.compactMap(URL.init(string:))
        #if os(tvOS)
        urls.append(appStoreURL)
        #else
        if let site = URL(string: website) { urls.append(site) }
        #endif
        return urls
    }
}

extension StreamingApp {
    static let espn = StreamingApp(id: "espn", name: "ESPN", urlSchemes: ["sportscenter://"],
                                   website: "https://www.espn.com/watch/", appStoreID: 317469184)
    static let foxOne = StreamingApp(id: "foxone", name: "FOX One", urlSchemes: ["foxone://"],
                                     website: "https://www.foxone.com", appStoreID: 6746049430)
    static let paramountPlus = StreamingApp(id: "paramount", name: "Paramount+",
                                            urlSchemes: ["pplus://", "paramountplus://", "cbsaa://"],
                                            website: "https://www.paramountplus.com", appStoreID: 530168168)
    static let peacock = StreamingApp(id: "peacock", name: "Peacock", urlSchemes: ["peacock://", "peacocktv://"],
                                      website: "https://www.peacocktv.com", appStoreID: 1508186374)
    static let hboMax = StreamingApp(id: "hbomax", name: "HBO Max", urlSchemes: ["hbomax://", "max://"],
                                     website: "https://play.hbomax.com", appStoreID: 1666653815)
    static let primeVideo = StreamingApp(id: "prime", name: "Prime Video", urlSchemes: ["aiv://", "primevideo://"],
                                         website: "https://www.primevideo.com", appStoreID: 545519333)
    static let dazn = StreamingApp(id: "dazn", name: "DAZN", urlSchemes: ["dazn://"],
                                   website: "https://www.dazn.com", appStoreID: 1129523589)
    static let youTubeTV = StreamingApp(id: "youtubetv", name: "YouTube TV", urlSchemes: ["youtubetv://"],
                                        website: "https://tv.youtube.com", appStoreID: 1193350206)
    static let netflix = StreamingApp(id: "netflix", name: "Netflix", urlSchemes: ["nflx://"],
                                      website: "https://www.netflix.com", appStoreID: 363590051)
    static let appleTV = StreamingApp(id: "appletv", name: "Apple TV", urlSchemes: ["videos://", "com.apple.tv://"],
                                      website: "https://tv.apple.com", appStoreID: 1174078549)
    static let mlb = StreamingApp(id: "mlb", name: "MLB", urlSchemes: ["mlbatbat://"],
                                  website: "https://www.mlb.com/tv", appStoreID: 493619333)
    static let nba = StreamingApp(id: "nba", name: "NBA", urlSchemes: ["nbaapp://", "gametime://"],
                                  website: "https://www.nba.com/watch", appStoreID: 484672289)
    static let nfl = StreamingApp(id: "nfl", name: "NFL", urlSchemes: ["nflmobile://", "nfl://"],
                                  website: "https://www.nfl.com/plus", appStoreID: 389781154)

    /// Which app carries a network, matched against ESPN's broadcast names
    /// (e.g. "FS1", "DAZN MIN", "ESPN+", "CBSSN"). First match wins.
    private static let rules: [(app: StreamingApp, exact: [String], prefixes: [String])] = [
        (.espn, ["abc", "secn", "accn", "sec network", "acc network", "longhorn network"], ["espn"]),
        (.foxOne, ["btn", "big ten network"], ["fox", "fs1", "fs2"]),
        (.paramountPlus, [], ["cbs", "paramount"]),
        (.peacock, ["usa", "usa net", "usa network", "universo"], ["nbc", "peacock", "telemundo"]),
        (.hboMax, ["tnt", "trutv", "tbs", "max", "hbo max", "tnt sports"], []),
        // MINNHL = Minnesota Wild local broadcasts, which stream on Prime Video.
        (.primeVideo, ["prime", "amazon", "minnhl"], ["prime video", "amazon prime"]),
        (.dazn, [], ["dazn"]),
        (.youTubeTV, [], ["youtube"]),
        (.netflix, [], ["netflix"]),
        (.appleTV, ["apple tv", "apple tv+", "mls season pass"], []),
        (.mlb, ["mlbn", "mlb network"], ["mlb.tv"]),
        (.nba, ["nba tv"], ["nba league pass"]),
        (.nfl, ["nfl net", "nfl network", "nfl+", "nfl plus"], []),
    ]

    static func app(forNetwork network: String) -> StreamingApp? {
        let name = network.lowercased().trimmingCharacters(in: .whitespaces)
        return rules.first { rule in
            rule.exact.contains(name) || rule.prefixes.contains { name.hasPrefix($0) }
        }?.app
    }

    /// Apps for a list of networks, de-duplicated, in the original order.
    static func apps(forNetworks networks: [String]) -> [StreamingApp] {
        var apps: [StreamingApp] = []
        for app in networks.compactMap(app(forNetwork:)) where !apps.contains(app) {
            apps.append(app)
        }
        return apps
    }
}
