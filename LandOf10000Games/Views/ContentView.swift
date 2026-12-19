import SwiftUI

/// Root view: your teams' games, calendar and standings, plus games around the world.
struct ContentView: View {
    @State private var model = ScheduleModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Next Up", systemImage: "sportscourt") {
                NextUpView(model: model)
            }
            Tab("Calendar", systemImage: "calendar") {
                CalendarView(model: model)
            }
            Tab("Standings", systemImage: "list.number") {
                StandingsView(model: model)
            }
            Tab("World", systemImage: "globe.americas.fill") {
                WorldMapView()
            }
        }
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.refresh() } }
        }
    }
}

/// Each team's next game, grouped by region.
struct NextUpView: View {
    let model: ScheduleModel

    var body: some View {
        NavigationStack {
            ScrollView {
                // Not lazy: the remote can only move to sections that exist.
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    ScreenTitle("Land of 10,000 Games")
                    ForEach(Team.Region.allCases, id: \.self) { region in
                        RegionSection(
                            region: region,
                            games: model.nextGames(in: region),
                            idleTeams: model.idleTeams(in: region),
                            isLoading: model.isLoading && model.lastUpdated == nil
                        )
                    }
                    LoadErrorNote(model: model)
                }
                .padding(Layout.padding)
            }
            .screenTitle("Land of 10,000 Games")
            #if os(iOS)
            .refreshable { await model.refresh() }
            #endif
        }
    }
}

private struct RegionSection: View {
    let region: Team.Region
    let games: [Game]
    let idleTeams: [Team]
    let isLoading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(region.rawValue)
                .font(.title2.bold())

            if isLoading {
                ProgressView()
            } else if games.isEmpty {
                Text("No upcoming games.")
                    .foregroundStyle(.secondary)
            } else {
                GameGrid(games: games)
            }

            if !idleTeams.isEmpty {
                Text("Off-season: " + idleTeams.map { "\($0.name) (\($0.sport))" }.joined(separator: ", "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Cards in columns. On Apple TV, each row accepts Up/Down across its full width, so a
/// row with fewer cards is never skipped.
private struct GameGrid: View {
    let games: [Game]

    var body: some View {
        #if os(tvOS)
        let columns = 3
        VStack(spacing: Layout.gridSpacing) {
            ForEach(Array(stride(from: 0, to: games.count, by: columns)), id: \.self) { start in
                HStack(spacing: Layout.gridSpacing) {
                    ForEach(0..<columns, id: \.self) { column in
                        if start + column < games.count {
                            GameCard(game: games[start + column])
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                        }
                    }
                }
                .focusSection()
            }
        }
        #else
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.cardMinWidth), spacing: Layout.gridSpacing)],
                  spacing: Layout.gridSpacing) {
            ForEach(games) { GameCard(game: $0) }
        }
        #endif
    }
}

/// On Apple TV a navigation title stays put and covers content as it scrolls, so the
/// title is part of the scrolling content there instead.
struct ScreenTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        #if os(tvOS)
        Text(title)
            .font(.title2.bold())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        #endif
    }
}

extension View {
    /// Navigation title everywhere except Apple TV (see `ScreenTitle`).
    @ViewBuilder
    func screenTitle(_ title: String) -> some View {
        #if os(tvOS)
        self
        #else
        navigationTitle(title)
        #endif
    }
}

struct LoadErrorNote: View {
    let model: ScheduleModel

    var body: some View {
        if !model.failedTeams.isEmpty {
            Text("Couldn't load \(model.failedTeams.count) schedule(s). They'll retry next time the app opens.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

enum Layout {
    #if os(tvOS)
    static let padding: CGFloat = 60
    static let sectionSpacing: CGFloat = 60
    static let gridSpacing: CGFloat = 48
    static let standingsLogo: CGFloat = 36
    #else
    static let standingsMinWidth: CGFloat = 340
    static let standingsLogo: CGFloat = 20
    static let cellSpacing: CGFloat = 12
    static let padding: CGFloat = 16
    static let sectionSpacing: CGFloat = 32
    static let gridSpacing: CGFloat = 16
    static let cardMinWidth: CGFloat = 300
    #endif
}

#Preview {
    ContentView()
}
