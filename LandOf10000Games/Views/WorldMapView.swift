import MapKit
import SwiftUI

/// Games around the world on a map, filtered by day, sport and your apps.
struct WorldMapView: View {
    @State private var model = WorldModel()
    @State private var camera: MapCameraPosition = WorldArea.world.camera
    /// Places zoomed into, most recent last; Back returns to the previous one.
    @State private var trail: [MKCoordinateRegion] = []
    @State private var area: WorldArea = .world
    @State private var clusters: [WorldCluster] = []
    @State private var opened: WorldCluster?
    @State private var choosingApps = false
    /// The highlighted pin (Apple TV).
    @State private var chosenPin: WorldCluster.ID?
    @FocusState private var stick: Stick?
    /// Highlight the middle pin once a zoom finishes.
    @State private var chooseAfterZoom = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: Size.gap) {
            whenRow
            sportRow
            map(model.games)
            areaRow
        }
        .padding(.horizontal, Size.edge)
        #if os(tvOS)
        .ignoresSafeArea(edges: .bottom)
        .padding(.bottom, 24)
        // Back zooms out first; from the whole world it behaves as usual.
        .onExitCommand(perform: trail.isEmpty ? nil : { zoomOut() })
        #else
        .padding(.bottom, Size.gap)
        #endif
        .task(id: LoadTrigger(when: model.when, isActive: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            // Keep scores and live games current while the map is open.
            while !Task.isCancelled {
                await model.load()
                try? await Task.sleep(for: .seconds(180))
            }
        }
        #if os(tvOS)
        .fullScreenCover(item: $opened) { WorldGameList(cluster: $0).background(.regularMaterial) }
        #else
        .sheet(item: $opened) { WorldGameList(cluster: $0) }
        #endif
        .sheet(isPresented: $choosingApps, onDismiss: { model.update() }) { MyAppsList() }
    }

    private struct LoadTrigger: Equatable {
        let when: WorldWhen
        let isActive: Bool
    }

    // MARK: - Filters

    private var whenRow: some View {
        let days = WorldWhen.allCases.map { when in
            Chip(title: when.rawValue, symbol: when == .live ? "dot.radiowaves.left.and.right" : nil, isOn: model.when == when) { model.when = when }
        }
        return ChipRow(chips: days + [
            Chip(title: "My apps only", symbol: model.onlyMyApps ? "checkmark.circle.fill" : "circle", isOn: model.onlyMyApps) { model.onlyMyApps.toggle() },
            Chip(title: "Choose apps", symbol: "slider.horizontal.3") { choosingApps = true },
        ]) {
            HStack(spacing: 8) {
                if model.isLoading { ProgressView().accessibilityLabel("Loading games") }
                Text(model.games.count == 1 ? "1 game" : "\(model.games.count) games").foregroundStyle(.secondary)
            }
            .font(.caption)
        }
    }

    private var sportRow: some View {
        // Keep the chosen sport visible even when it has no games.
        let sports = Sport.allCases.filter { model.counts[$0] != nil || $0 == model.sport }.map { sport in
            Chip(title: "\(sport.rawValue) \(model.counts[sport] ?? 0)", symbol: sport.symbol, isOn: model.sport == sport) {
                model.sport = model.sport == sport ? nil : sport
            }
        }
        return ChipRow(chips: [Chip(title: "All sports", symbol: "globe", isOn: model.sport == nil) { model.sport = nil }] + sports)
    }

    private var areaRow: some View {
        let areas = WorldArea.allCases.map { choice in
            Chip(title: choice.rawValue, isOn: trail.isEmpty && area == choice) { go(to: choice) }
        }
        return ChipRow(chips: (trail.isEmpty ? [] : [Chip(title: "Zoom out", symbol: "minus.magnifyingglass") { zoomOut() }]) + areas)
    }

    // MARK: - Map

    private func map(_ games: [WorldGame]) -> some View {
        GeometryReader { space in
            MapReader { proxy in
                Map(position: $camera, interactionModes: Size.interaction) {
                    #if !os(tvOS)
                    ForEach(clusters) { cluster in
                        Annotation(cluster.placeName, coordinate: cluster.coordinate) {
                            Button { select(cluster) } label: { Pin(cluster: cluster, isFocused: false) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(cluster.placeName), \(cluster.games.count) games")
                        }
                        .annotationTitles(.hidden)
                    }
                    #endif
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                #if os(tvOS)
                .disabled(true)
                .overlay { if showsWholeWorld { WholeWorldMap(size: space.size).transition(.opacity) } }
                .overlay { pins(in: space.size) }
                #endif
                .onMapCameraChange(frequency: .onEnd) { _ in
                    regroup(games, proxy: proxy, size: space.size)
                    if chooseAfterZoom {
                        chooseAfterZoom = false
                        chosenPin = middlePin(in: space.size)
                    }
                }
                .onChange(of: games, initial: true) { regroup(games, proxy: proxy, size: space.size) }
                .onChange(of: space.size) { regroup(games, proxy: proxy, size: space.size) }
                .onChange(of: showsWholeWorld) {
                    // The whole world needs no camera move, so there's nothing to wait for.
                    guard showsWholeWorld else { return }
                    regroup(games, proxy: proxy, size: space.size)
                    chosenPin = middlePin(in: space.size)
                    chooseAfterZoom = false
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay { preview(in: space.size) }
            .overlay { if games.isEmpty && !model.isLoading { empty } }
            .overlay(alignment: .topLeading) { note }
        }
    }

    #if os(tvOS)
    private func pins(in size: CGSize) -> some View {
        ZStack {
            ForEach(clusters) { cluster in
                let isChosen = stick != nil && chosenPin == cluster.id
                Pin(cluster: cluster, isFocused: isChosen)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(cluster.placeName), \(cluster.games.count) games")
                    .position(cluster.point)
                    .zIndex(isChosen ? 1 : 0)
            }
            joystick(in: size)
        }
        .frame(width: size.width, height: size.height)
        .focusSection()
        .onChange(of: stick) { old, new in
            guard let new, new != .center else { return }
            // Arriving from another row isn't a move.
            if old == .center, let next = nextPin(new, in: size) { chosenPin = next }
            stick = .center
        }
    }

    /// Apple TV's own highlight only looks straight ahead, which strands scattered pins.
    /// So the map holds the highlight in the middle, with an invisible strip on each side:
    /// landing on a strip means "move that way", and the highlight returns to the middle.
    /// With no pin further up or down, that strip is absent and the highlight moves on to
    /// the buttons above or below the map.
    private func joystick(in size: CGSize) -> some View {
        ZStack {
            Button {
                if let cluster = clusters.first(where: { $0.id == chosenPin }) ?? clusters.first { select(cluster) }
            } label: { Color.clear }
                .buttonStyle(InvisibleButtonStyle())
                .frame(width: size.width * 0.5, height: size.height * 0.5)
                .focused($stick, equals: .center)
                .accessibilityLabel(clusters.first { $0.id == chosenPin }.map { "Map: \($0.placeName), \($0.games.count) games" } ?? "Map")
            ForEach([Stick.up, .down, .left, .right], id: \.self) { side in
                if nextPin(side, in: size) != nil {
                    let isRow = side == .up || side == .down
                    Color.clear
                        .contentShape(Rectangle())
                        .frame(width: isRow ? size.width * 0.5 : size.width * 0.2, height: isRow ? size.height * 0.2 : size.height * 0.5)
                        .focusable()
                        .focused($stick, equals: side)
                        .accessibilityHidden(true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: side.alignment)
                }
            }
        }
    }

    private func nextPin(_ direction: Stick, in size: CGSize) -> WorldCluster.ID? {
        guard let current = clusters.first(where: { $0.id == chosenPin }) else { return middlePin(in: size) }
        return WorldCluster.next(from: current, toward: direction, in: clusters)?.id
    }
    #endif

    /// What's at the highlighted pin (Apple TV).
    @ViewBuilder
    private func preview(in size: CGSize) -> some View {
        #if os(tvOS)
        if stick != nil, let cluster = clusters.first(where: { $0.id == chosenPin }) {
            VStack(alignment: .leading, spacing: 10) {
                Text(cluster.placeName).font(.headline)
                ForEach(cluster.games.sorted { $0.isLive && !$1.isLive }.prefix(3)) { game in
                    VStack(alignment: .leading, spacing: 2) {
                        Label(game.title, systemImage: game.sport.symbol).font(.caption.bold()).lineLimit(1)
                        WorldGameTime(game: game).font(.caption2)
                    }
                }
                Text(cluster.isOnePlace ? "Press to see \(cluster.games.count == 1 ? "it" : "all \(cluster.games.count)")" : "\(cluster.games.count) games · press to zoom in")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(width: 480, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(20)
            // Bottom left is open ocean on the world map; switch sides if the pin is there.
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: cluster.point.x < 600 && cluster.point.y > size.height - 380 ? .bottomTrailing : .bottomLeading)
            .allowsHitTesting(false)
        }
        #endif
    }

    private var empty: some View {
        ContentUnavailableView(
            model.when == .live ? "Nothing live right now" : "No games here",
            systemImage: "globe",
            description: Text(model.onlyMyApps || model.sport != nil ? "Try another sport, or turn off My apps only." : "Try another day.")
        )
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var note: some View {
        let parts = [
            model.failures.isEmpty ? nil : "Couldn't load \(model.failures.joined(separator: ", ")); retrying soon",
            model.unplaced > 0 ? "\(model.unplaced) game\(model.unplaced == 1 ? "" : "s") couldn't be placed" : nil,
        ].compactMap { $0 }
        if !parts.isEmpty && !model.isLoading {
            Text(parts.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(10)
                .background(.regularMaterial, in: Capsule())
                .padding(16)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Moving around

    private var showsWholeWorld: Bool {
        #if os(tvOS)
        trail.isEmpty && area == .world
        #else
        false
        #endif
    }

    private func regroup(_ games: [WorldGame], proxy: MapProxy, size: CGSize) {
        guard size.width > 0 else { return }
        clusters = WorldCluster.make(games, spacing: Size.pinSpacing, in: size) { coordinate in
            #if os(tvOS)
            if showsWholeWorld { return WholeWorldMap.point(for: coordinate, in: size) }
            #endif
            return proxy.convert(coordinate, to: .local)
        }
        // New pins can replace the highlighted one (a filter changed, or games finished).
        if !clusters.contains(where: { $0.id == chosenPin }) { chosenPin = middlePin(in: size) }
    }

    private func middlePin(in size: CGSize) -> WorldCluster.ID? {
        clusters.min { a, b in
            hypot(a.point.x - size.width / 2, a.point.y - size.height / 2) < hypot(b.point.x - size.width / 2, b.point.y - size.height / 2)
        }?.id
    }

    private func select(_ cluster: WorldCluster) {
        if cluster.isOnePlace {
            opened = cluster
        } else {
            move(to: cluster.region)
            trail.append(cluster.region)
        }
    }

    private func zoomOut() {
        trail.removeLast()
        chooseAfterZoom = true
        withAnimation(.easeInOut(duration: 0.6)) { camera = trail.last.map { .region($0) } ?? area.camera }
    }

    private func go(to choice: WorldArea) {
        trail = []
        area = choice
        withAnimation(.easeInOut(duration: 0.6)) { camera = choice.camera }
    }

    private func move(to region: MKCoordinateRegion) {
        chooseAfterZoom = true
        withAnimation(.easeInOut(duration: 0.6)) { camera = .region(region) }
    }

    private enum Size {
        #if os(tvOS)
        static let gap: CGFloat = 14
        static let edge: CGFloat = 0
        static let pinSpacing: CGFloat = 104
        static var interaction: MapInteractionModes { [] }
        #else
        static let gap: CGFloat = 8
        static let edge: CGFloat = 12
        static let pinSpacing: CGFloat = 46
        static var interaction: MapInteractionModes { [.pan, .zoom] }
        #endif
    }
}

// MARK: - Pieces

#if os(tvOS)
/// The whole world at once. Apple's maps won't zoom out that far on a TV-sized screen, but
/// half the world fits, so this puts two halves side by side.
private struct WholeWorldMap: View {
    let size: CGSize

    /// Top edge, as a fraction of the (square) world map: about 64° north. The bottom works
    /// out to roughly 41° south, which takes in Australia and most of New Zealand.
    private static let top = 0.265

    var body: some View {
        HStack(spacing: 0) {
            half(0)
            half(1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func half(_ index: Double) -> some View {
        let world = MKMapRect.world
        return FixedMap(rect: MKMapRect(x: world.minX + world.width / 2 * index, y: world.minY + world.height * Self.top,
                                        width: world.width / 2, height: world.height * size.height / size.width))
            .frame(width: size.width / 2, height: size.height)
    }

    /// SwiftUI's map rounds the area it's asked for, which would show as a seam.
    private struct FixedMap: UIViewRepresentable {
        let rect: MKMapRect

        final class MapView: MKMapView {
            var rect = MKMapRect.world
            override func layoutSubviews() {
                super.layoutSubviews()
                setVisibleMapRect(rect, animated: false)
            }
        }

        func makeUIView(context: Context) -> MapView {
            let map = MapView()
            let style = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
            style.pointOfInterestFilter = .excludingAll
            map.preferredConfiguration = style
            map.isUserInteractionEnabled = false
            map.rect = rect
            return map
        }

        func updateUIView(_ map: MapView, context: Context) {
            map.rect = rect
            map.setNeedsLayout()
        }
    }

    /// Where a place falls; places beyond the top or bottom are kept at the edge.
    static func point(for coordinate: CLLocationCoordinate2D, in size: CGSize) -> CGPoint {
        let point = MKMapPoint(coordinate), world = MKMapRect.world
        let y = ((point.y - world.minY) / world.height - top) * size.width
        return CGPoint(x: (point.x - world.minX) / world.width * size.width, y: min(max(y, 40), size.height - 40))
    }
}
#endif

private struct Pin: View {
    let cluster: WorldCluster
    let isFocused: Bool

    var body: some View {
        ZStack {
            Circle().fill((cluster.sport?.color ?? .blue).gradient)
            Circle().strokeBorder(.white, lineWidth: isFocused ? 6 : 2)
            if cluster.games.count == 1, let sport = cluster.sport {
                Image(systemName: sport.symbol).font(.system(size: size * 0.42))
            } else {
                Text("\(cluster.games.count)").font(.system(size: size * 0.42, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).padding(4)
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .overlay(alignment: .topTrailing) {
            // Something here is on right now.
            if cluster.liveCount > 0 {
                Circle().fill(.red).strokeBorder(.white, lineWidth: 2).frame(width: size * 0.36, height: size * 0.36)
            }
        }
        .shadow(radius: isFocused ? 14 : 3)
        .scaleEffect(isFocused ? 1.3 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }

    private var size: CGFloat {
        #if os(tvOS)
        cluster.games.count >= 10 ? 76 : 62
        #else
        cluster.games.count >= 10 ? 40 : 34
        #endif
    }
}

/// The pins show the highlight, so the button itself draws nothing.
private struct InvisibleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

private struct Chip {
    let title: String
    var symbol: String?
    var isOn = false
    let action: () -> Void
}

/// A row of buttons, with an optional note after them.
private struct ChipRow<Note: View>: View {
    let chips: [Chip]
    @ViewBuilder var note: () -> Note
    @FocusState private var focused: Int?

    /// Stands for the empty space after the last chip.
    private static var rest: Int { -1 }

    init(chips: [Chip], @ViewBuilder note: @escaping () -> Note) {
        self.chips = chips
        self.note = note
    }

    var body: some View {
        #if os(tvOS)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                buttons
                // Without this, Up and Down skip the row from anywhere beyond its last
                // chip, because there'd be nothing there to land on.
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: 48)
                    .contentShape(Rectangle())
                    .focusable()
                    .focused($focused, equals: Self.rest)
                    .accessibilityHidden(true)
            }
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 12) { buttons } }
                .scrollClipDisabled()
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .onChange(of: focused) { _, new in
            if new == Self.rest { focused = chips.count - 1 }
        }
        #else
        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 12) { buttons } }
        #endif
    }

    @ViewBuilder
    private var buttons: some View {
        ForEach(Array(chips.enumerated()), id: \.element.title) { index, chip in
            Button(action: chip.action) {
                HStack(spacing: 6) {
                    if let symbol = chip.symbol { Image(systemName: symbol) }
                    Text(chip.title).lineLimit(1)
                }
                .fixedSize()
            }
            .buttonStyle(ChipStyle(isOn: chip.isOn))
            .focused($focused, equals: index)
            .accessibilityAddTraits(chip.isOn ? .isSelected : [])
        }
        note()
    }
}

extension ChipRow where Note == EmptyView {
    init(chips: [Chip]) { self.init(chips: chips) { EmptyView() } }
}

private struct ChipStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View { Label(configuration: configuration, isOn: isOn) }

    private struct Label: View {
        let configuration: Configuration
        let isOn: Bool
        @Environment(\.isFocused) private var isFocused

        var body: some View {
            configuration.label
                .font(.caption.weight(isOn ? .bold : .medium))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .foregroundStyle(isFocused ? AnyShapeStyle(.black) : isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(isFocused ? AnyShapeStyle(.white) : isOn ? AnyShapeStyle(.blue) : AnyShapeStyle(.quaternary), in: Capsule())
                .scaleEffect(isFocused ? 1.08 : 1)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .animation(.easeOut(duration: 0.12), value: isFocused)
        }
    }
}

/// "Live · 62'" or "Sat 3:00 PM".
private struct WorldGameTime: View {
    let game: WorldGame

    var body: some View {
        if game.isLive {
            Text("Live" + (game.liveDetail.isEmpty || game.liveDetail == "Live" ? "" : " · \(game.liveDetail)")).foregroundStyle(.red).bold()
        } else if Calendar.current.isDateInToday(game.start) {
            Text(game.start, format: .dateTime.hour().minute())
        } else {
            Text(game.start, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
        }
    }
}

/// The games at one place; choosing one opens its app.
private struct WorldGameList: View {
    let cluster: WorldCluster
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(cluster.games.sorted { $0.isLive && !$1.isLive }) { game in
                WatchButton(target: WatchTarget(game)) {
                    HStack(spacing: 16) {
                        ForEach(game.sides, id: \.name) { TeamLogo(url: $0.logo, size: logoSize) }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(game.title).font(.headline)
                            SwiftUI.Label(game.competition, systemImage: game.sport.symbol).font(.caption).foregroundStyle(.secondary)
                            WorldGameTime(game: game).font(.caption)
                            if let watch = game.watchText {
                                SwiftUI.Label(watch, systemImage: "play.tv").font(.caption.bold())
                                    .foregroundStyle(game.watchApps.contains(where: MyApps.shared.has) ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                            } else {
                                Text("No US channel listed").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                #if !os(tvOS)
                .buttonStyle(.plain)
                #endif
            }
            .navigationTitle(cluster.placeName)
            #if !os(tvOS)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            #endif
        }
    }

    private var logoSize: CGFloat {
        #if os(tvOS)
        64
        #else
        30
        #endif
    }
}

/// Which streaming apps you have.
private struct MyAppsList: View {
    @Environment(\.dismiss) private var dismiss
    private let apps = MyApps.shared

    var body: some View {
        NavigationStack {
            List(StreamingApp.all) { app in
                Toggle(app.name, isOn: Binding(get: { apps.has(app) }, set: { apps.set(app, owned: $0) }))
            }
            .navigationTitle("My apps")
            #if !os(tvOS)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            #endif
        }
    }
}
