import CoreLocation
import MapKit
import SwiftUI

/// Games close enough together on screen to share one pin.
struct WorldCluster: Identifiable {
    let id: String
    let games: [WorldGame]
    let point: CGPoint
    let coordinate: CLLocationCoordinate2D

    var liveCount: Int { games.count { $0.isLive } }
    /// The sport to color the pin by, if they're all the same.
    var sport: Sport? {
        let first = games[0].sport
        return games.allSatisfy { $0.sport == first } ? first : nil
    }

    /// All in (about) the same place, so zooming in wouldn't separate them.
    var isOnePlace: Bool {
        let latitudes = games.map(\.latitude), longitudes = games.map(\.longitude)
        return latitudes.max()! - latitudes.min()! < 0.12 && longitudes.max()! - longitudes.min()! < 0.12
    }

    /// "London, England" or "12 places".
    var placeName: String {
        let names = Set(games.map(\.place.label))
        return names.count == 1 ? names.first! : "\(names.count) places"
    }

    /// The area to zoom to, with some margin.
    var region: MKCoordinateRegion {
        let latitudes = games.map(\.latitude), longitudes = games.map(\.longitude)
        let (south, north, west, east) = (latitudes.min()!, latitudes.max()!, longitudes.min()!, longitudes.max()!)
        return MKCoordinateRegion(
            center: .init(latitude: (south + north) / 2, longitude: (west + east) / 2),
            span: .init(latitudeDelta: min(max((north - south) * 1.5, 0.6), 130), longitudeDelta: min(max((east - west) * 1.35, 1.2), 300))
        )
    }

    /// Groups games whose pins would be within `spacing` points of each other.
    static func make(_ games: [WorldGame], spacing: CGFloat, in size: CGSize, project: (CLLocationCoordinate2D) -> CGPoint?) -> [WorldCluster] {
        // Same city first, then merge neighbors, biggest first so big cities anchor the pins.
        struct Spot: Hashable { let latitude: Double, longitude: Double }
        let spots = Dictionary(grouping: games) { Spot(latitude: $0.latitude, longitude: $0.longitude) }
            .sorted { ($1.value.count, $0.key.latitude, $0.key.longitude) < ($0.value.count, $1.key.latitude, $1.key.longitude) }
        var groups: [(point: CGPoint, coordinate: CLLocationCoordinate2D, games: [WorldGame])] = []
        for (spot, games) in spots {
            let coordinate = CLLocationCoordinate2D(latitude: spot.latitude, longitude: spot.longitude)
            guard let point = project(coordinate), (0...size.width).contains(point.x), (0...size.height).contains(point.y) else { continue }
            if let index = groups.firstIndex(where: { hypot($0.point.x - point.x, $0.point.y - point.y) < spacing }) {
                groups[index].games += games
            } else {
                groups.append((point, coordinate, games))
            }
        }
        return groups.map { group in
            WorldCluster(id: "\(group.coordinate.latitude),\(group.coordinate.longitude)", games: group.games.sorted { ($0.start, $0.id) < ($1.start, $1.id) },
                         point: group.point, coordinate: group.coordinate)
        }
    }
}

/// Where the Apple TV map's highlight is resting: the middle, or a strip on one side.
enum Stick: Hashable {
    case center, up, down, left, right

    var alignment: Alignment {
        switch self {
        case .center: .center
        case .up: .top
        case .down: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }
}

extension WorldCluster {
    /// The pin to move to: nearest in that direction, preferring ones straight ahead.
    static func next(from current: WorldCluster, toward direction: Stick, in clusters: [WorldCluster]) -> WorldCluster? {
        func score(_ other: WorldCluster) -> CGFloat? {
            let dx = other.point.x - current.point.x, dy = other.point.y - current.point.y
            let (ahead, aside): (CGFloat, CGFloat) = switch direction {
            case .up: (-dy, abs(dx))
            case .down: (dy, abs(dx))
            case .left: (-dx, abs(dy))
            case .right, .center: (dx, abs(dy))
            }
            guard ahead > 1 else { return nil }
            // Up and Down must also be able to leave the map, so they don't reach far sideways.
            if direction == .up || direction == .down, aside > ahead * 2.5 { return nil }
            return ahead + aside * 1.8
        }
        return clusters.filter { $0.id != current.id }.compactMap { cluster in score(cluster).map { (cluster, $0) } }
            .min { $0.1 < $1.1 }?.0
    }
}

/// Places to jump to.
enum WorldArea: String, CaseIterable, Identifiable {
    case world = "World", northAmerica = "North America", southAmerica = "South America", europe = "Europe"
    case africa = "Africa", asia = "Asia", oceania = "Oceania"

    var id: String { rawValue }

    var camera: MapCameraPosition {
        // A region this wide gets centered on the wrong side of the world.
        self == .world ? .camera(MapCamera(centerCoordinate: .init(latitude: 22, longitude: 5), distance: 60_000_000)) : .region(region)
    }

    var region: MKCoordinateRegion {
        switch self {
        case .world: Self.region(22, 5, 120, 340)
        case .northAmerica: Self.region(39, -96, 36, 62)
        case .southAmerica: Self.region(-18, -62, 62, 70)
        case .europe: Self.region(50, 9, 30, 48)
        case .africa: Self.region(3, 20, 72, 84)
        case .asia: Self.region(28, 88, 62, 100)
        case .oceania: Self.region(-28, 150, 42, 72)
        }
    }

    private static func region(_ latitude: Double, _ longitude: Double, _ height: Double, _ width: Double) -> MKCoordinateRegion {
        MKCoordinateRegion(center: .init(latitude: latitude, longitude: longitude), span: .init(latitudeDelta: height, longitudeDelta: width))
    }
}
