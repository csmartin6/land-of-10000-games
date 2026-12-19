import CoreLocation

/// Turns ESPN's city names into map positions.
///
/// Uses a bundled list (Resources/places.tsv: coordinates from Wikidata, CC0) and asks
/// Apple's geocoder about anything else, remembering the answers.
actor PlaceFinder {
    static let shared = PlaceFinder()

    private typealias Position = [Double] // latitude, longitude

    private static let cacheKey = "places.v1"
    /// Apple limits how fast places can be looked up.
    private static let lookupsPerLaunch = 40

    private lazy var bundled: [String: Position] = Self.loadBundled()
    private var found = (UserDefaults.standard.dictionary(forKey: cacheKey) as? [String: Position]) ?? [:]
    private var lookups = 0
    private var unknown = Set<String>()

    /// Games with positions filled in; ones that can't be placed are left out.
    /// `thorough` also asks the geocoder, which is slower.
    func placing(_ games: [WorldGame], thorough: Bool) async -> [WorldGame] {
        var placed: [WorldGame] = []
        for var game in games {
            var position = known(game.place)
            if position == nil, thorough { position = await lookUp(game.place) }
            guard let position, position.count == 2 else { continue }
            game.latitude = position[0]
            game.longitude = position[1]
            placed.append(game)
        }
        return placed
    }

    private func known(_ place: WorldGame.Place) -> [Double]? {
        let (city, state, country) = (place.city, place.state, place.country)
        var keys = ["\(city)|\(state)|\(country)", "\(city)|\(state)|", "\(city)|\(state)|USA", "\(city)||\(state)", "\(city)||\(country)", "\(city)|\(country)|"]
        // Names alone are ambiguous ("Birmingham"), so only when no country is given.
        if state.isEmpty && country.isEmpty { keys.append(city) }
        for key in keys where !city.isEmpty {
            if let position = bundled[key] { return position }
        }
        return bundled[place.venue] ?? found[cacheKey(place)]
    }

    private func cacheKey(_ place: WorldGame.Place) -> String {
        [place.venue, place.city, place.state, place.country].joined(separator: "|")
    }

    private func lookUp(_ place: WorldGame.Place) async -> [Double]? {
        let key = cacheKey(place)
        let query = [place.city.isEmpty ? place.venue : place.city, place.state, place.country].filter { !$0.isEmpty }.joined(separator: ", ")
        guard !query.isEmpty, !unknown.contains(key), lookups < Self.lookupsPerLaunch, !Task.isCancelled else { return nil }
        lookups += 1
        guard let location = try? await CLGeocoder().geocodeAddressString(query).first?.location else {
            unknown.insert(key)
            return nil
        }
        let position = [location.coordinate.latitude, location.coordinate.longitude]
        found[key] = position
        UserDefaults.standard.set(found, forKey: Self.cacheKey)
        return position
    }

    private static func loadBundled() -> [String: Position] {
        guard let url = Bundle.main.url(forResource: "places", withExtension: "tsv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        var places: [String: Position] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t")
            if parts.count == 3, let latitude = Double(parts[1]), let longitude = Double(parts[2]) {
                places[String(parts[0])] = [latitude, longitude]
            }
        }
        return places
    }
}
