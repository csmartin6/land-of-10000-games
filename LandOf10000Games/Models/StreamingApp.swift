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
    /// Web addresses the app claims as universal links, so opening them (app-only)
    /// launches the app. Needed on Apple TV, where e.g. HBO Max has no working URL
    /// scheme. Confirmed on a real Apple TV except ESPN's, RugbyPass TV's and Willow's.
    private var universalLinks: [String] {
        switch id {
        case "hbomax": ["https://play.hbomax.com/"]
        case "peacock": ["https://www.peacocktv.com/watch/home"]
        case "prime": ["https://app.primevideo.com/"]
        case "netflix": ["https://www.netflix.com/browse"]
        case "espn": ["https://www.espn.com/watch/"]
        case "rugbypass": ["https://rugbypass.tv/home"]
        case "willow": ["https://www.willow.tv/"]
        default: []
        }
    }

    /// URLs to try, in order. The last one is the fallback (App Store page on Apple TV,
    /// website on iPhone/iPad) and is opened normally; the rest only open an app.
    func candidateURLs(preferred: [URL] = []) -> [URL] {
        var urls = preferred + universalLinks.compactMap(URL.init(string:)) + urlSchemes.compactMap(URL.init(string:))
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
    static let dazn = StreamingApp(id: "dazn", name: "DAZN", urlSchemes: ["open.dazn.com://", "dazn://"],
                                   website: "https://www.dazn.com", appStoreID: 1129523589)
    static let youTubeTV = StreamingApp(id: "youtubetv", name: "YouTube TV", urlSchemes: ["youtubetv://"],
                                        website: "https://tv.youtube.com", appStoreID: 1193350206)
    static let netflix = StreamingApp(id: "netflix", name: "Netflix", urlSchemes: ["nflx://"],
                                      website: "https://www.netflix.com", appStoreID: 363590051)
    static let appleTV = StreamingApp(id: "appletv", name: "Apple TV", urlSchemes: ["videos://", "com.apple.tv://"],
                                      website: "https://tv.apple.com", appStoreID: 1174078549)
    static let mlb = StreamingApp(id: "mlb", name: "MLB", urlSchemes: ["mlbatbat://"],
                                  website: "https://www.mlb.com/tv", appStoreID: 493619333)
    static let nba = StreamingApp(id: "nba", name: "NBA", urlSchemes: ["gametime://"],
                                  website: "https://www.nba.com/watch", appStoreID: 484672289)
    static let nfl = StreamingApp(id: "nfl", name: "NFL", urlSchemes: ["nflmobile://", "nfl://"],
                                  website: "https://www.nfl.com/plus", appStoreID: 389781154)

    static let rugbyPass = StreamingApp(id: "rugbypass", name: "RugbyPass TV", urlSchemes: [],
                                        website: "https://rugbypass.tv", appStoreID: 6456941954)
    static let willow = StreamingApp(id: "willow", name: "Willow", urlSchemes: ["willow://"],
                                     website: "https://www.willow.tv", appStoreID: 370916083)

    static let all: [StreamingApp] = [.espn, .foxOne, .peacock, .paramountPlus, .hboMax, .primeVideo, .dazn, .netflix, .appleTV,
                                      .rugbyPass, .willow, .mlb, .nba, .nfl, .youTubeTV]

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
        (.rugbyPass, [], ["rugbypass"]),
        (.willow, [], ["willow"]),
        (.nfl, ["nfl net", "nfl network", "nfl+", "nfl plus"], []),
    ]

    /// Deep link straight to a network's live stream, for TV networks whose app supports it.
    ///
    /// Confirmed formats (from Apple TV app sports data): `showWatchStream?playChannel=espn1`
    /// and `…=sec` for ESPN, `foxone://channel/fs1` for FOX One. The other channel names
    /// follow the same pattern; if one is wrong, the app still opens via the fallbacks.
    static func channelLink(forNetwork network: String) -> URL? {
        let espn = "sportscenter://x-callback-url/showWatchStream?playChannel="
        let fox = "foxone://channel/"
        let link: String? = switch network.lowercased().trimmingCharacters(in: .whitespaces) {
        case "espn": espn + "espn1"
        case "espn2": espn + "espn2"
        case "espnu": espn + "espnu"
        case "espnews": espn + "espnews"
        case "espn deportes": espn + "espndeportes"
        case "sec network", "secn": espn + "sec"
        case "acc network", "accn": espn + "acc"
        case "fox": fox + "fox"
        case "fs1": fox + "fs1"
        case "fs2": fox + "fs2"
        case "btn", "big ten network": fox + "btn"
        case "fox deportes": fox + "foxdeportes"
        default: nil
        }
        return link.flatMap(URL.init(string:))
    }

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
