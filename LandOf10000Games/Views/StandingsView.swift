import SwiftUI

/// Each followed team's division/conference table.
struct StandingsView: View {
    let model: ScheduleModel

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    ForEach(Team.Region.allCases, id: \.self) { region in
                        VStack(alignment: .leading, spacing: Layout.gridSpacing) {
                            Text(region.rawValue)
                                .font(.title2.bold())
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.standingsMinWidth), spacing: Layout.gridSpacing, alignment: .top)],
                                      alignment: .leading, spacing: Layout.gridSpacing) {
                                ForEach(Team.all.filter { $0.region == region }) { team in
                                    if let standings = model.standingsByTeam[team.id] {
                                        StandingsCard(standings: standings, isOffSeason: model.isIdle(team))
                                    } else if model.lastUpdated != nil {
                                        StandingsUnavailable(team: team)
                                    }
                                }
                            }
                        }
                    }
                    if model.isLoading && model.lastUpdated == nil {
                        ProgressView()
                    }
                }
                .padding(Layout.padding)
            }
            .navigationTitle("Standings")
            #if os(iOS)
            .refreshable { await model.refresh() }
            #endif
        }
    }
}

private struct StandingsCard: View {
    let standings: Standings
    let isOffSeason: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                SportLabel(team: standings.team)
                Spacer()
                if isOffSeason {
                    Text("Final")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(standings.placeSummary)
                .font(.headline)

            Grid(alignment: .leading, horizontalSpacing: Layout.cellSpacing, verticalSpacing: 6) {
                GridRow {
                    Text("").gridColumnAlignment(.trailing)
                    Text("Team")
                    ForEach(standings.columns, id: \.self) { header in
                        Text(header).gridColumnAlignment(.trailing)
                    }
                }
                .font(.caption2.bold())
                .foregroundStyle(.secondary)

                ForEach(Array(standings.rows.enumerated()), id: \.element.id) { index, row in
                    GridRow {
                        Text("\(index + 1)")
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            TeamLogo(url: row.logo, size: Layout.standingsLogo)
                            Text(row.name).lineLimit(1)
                        }
                        ForEach(Array(row.values.enumerated()), id: \.offset) { _, value in
                            Text(value).monospacedDigit()
                        }
                    }
                    .font(row.isFollowed ? .footnote.bold() : .footnote)
                    .foregroundStyle(row.isFollowed ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .padding(.vertical, 2)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
        #if os(tvOS)
        // Focusable so the remote can scroll through the cards.
        .focusable()
        #endif
    }
}

private struct StandingsUnavailable: View {
    let team: Team

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SportLabel(team: team)
            Text("Standings unavailable")
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
        #if os(tvOS)
        .focusable()
        #endif
    }
}
