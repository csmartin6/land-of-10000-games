import SwiftUI

/// Root view: "Next Up" and "Calendar" tabs sharing one schedule model.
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
                LazyVStack(alignment: .leading, spacing: Layout.sectionSpacing) {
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
            .navigationTitle("Land of 10,000 Games")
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.cardMinWidth), spacing: Layout.gridSpacing)],
                          spacing: Layout.gridSpacing) {
                    ForEach(games) { GameCard(game: $0) }
                }
            }

            if !idleTeams.isEmpty {
                Text("Off-season: " + idleTeams.map { "\($0.name) (\($0.sport))" }.joined(separator: ", "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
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
    static let cardMinWidth: CGFloat = 480
    static let standingsMinWidth: CGFloat = 820
    static let standingsLogo: CGFloat = 36
    static let cellSpacing: CGFloat = 28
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
