import SwiftUI

/// For each followed team, the tables that decide whether it makes the postseason.
struct StandingsView: View {
    let model: ScheduleModel

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Layout.sectionSpacing) {
                    ScreenTitle("Standings")
                    ForEach(Team.Region.allCases, id: \.self) { region in
                        VStack(alignment: .leading, spacing: Layout.gridSpacing) {
                            Text(region.rawValue)
                                .font(.title2.bold())
                            CardStack {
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
            .screenTitle("Standings")
            #if os(iOS)
            .refreshable { await model.refresh() }
            #endif
        }
    }
}

/// One card per row on Apple TV, so Up/Down simply walks the page; a grid elsewhere.
private struct CardStack<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        #if os(tvOS)
        VStack(spacing: Layout.gridSpacing, content: content)
        #else
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.standingsMinWidth), spacing: Layout.gridSpacing, alignment: .top)],
                  alignment: .leading, spacing: Layout.gridSpacing, content: content)
        #endif
    }
}

#if os(tvOS)
/// A table the remote can scroll: rows are grouped into highlightable blocks short
/// enough to fit on screen, so every row of a long league can be reached.
private struct RemoteTable: View {
    let standings: Standings
    let table: Standings.Table
    private static let maxBlock = 10

    var body: some View {
        VStack(spacing: 4) {
            line(rank: "", outlook: .none, logo: nil, name: "Team", values: standings.columns)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 16)
            ForEach(blocks, id: \.lowerBound) { block in
                FocusBlock {
                    ForEach(block, id: \.self) { index in
                        let row = table.rows[index]
                        line(rank: "\(index + 1)", outlook: row.outlook, logo: row.logo, name: row.name, values: row.values)
                            .font(row.isFollowed ? .footnote.bold() : .footnote)
                            .foregroundStyle(row.isFollowed ? AnyShapeStyle(.yellow) : AnyShapeStyle(.primary))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(standings.team.name), \(table.name), places \(block.lowerBound + 1) to \(block.upperBound)")
            }
        }
    }

    /// Evenly sized blocks: 18 teams → 9 + 9, not 10 + 8.
    private var blocks: [Range<Int>] {
        let count = table.rows.count
        guard count > 0 else { return [] }
        let blockCount = (count + Self.maxBlock - 1) / Self.maxBlock
        return (0..<blockCount).map { (count * $0 / blockCount)..<(count * ($0 + 1) / blockCount) }
    }

    private func line(rank: String, outlook: Standings.Outlook, logo: URL?, name: String, values: [String]) -> some View {
        HStack(spacing: 20) {
            OutlookDot(outlook: outlook)
            Text(rank).foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            if let logo { TeamLogo(url: logo, size: Layout.standingsLogo) }
            Text(name).lineLimit(1)
            Spacer()
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Text(value).monospacedDigit().frame(width: 120, alignment: .trailing)
            }
        }
    }
}

/// Content that visibly lights up when the remote moves to it.
private struct FocusBlock<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 8, content: content)
            .padding(16)
            .background(.white.opacity(isFocused ? 0.2 : 0), in: RoundedRectangle(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(isFocused ? 0.8 : 0), lineWidth: 3)
            }
            .focusable()
            .focused($isFocused)
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}
#endif

#if !os(tvOS)
private struct CompactTable: View {
    let columns: [String]
    let table: Standings.Table

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Layout.cellSpacing, verticalSpacing: 6) {
            GridRow {
                Text("").gridColumnAlignment(.trailing)
                Text("Team")
                ForEach(columns, id: \.self) { header in
                    Text(header).gridColumnAlignment(.trailing)
                }
            }
            .font(.caption2.bold())
            .foregroundStyle(.secondary)

            ForEach(Array(table.rows.enumerated()), id: \.element.id) { index, row in
                GridRow {
                    HStack(spacing: 4) {
                        OutlookDot(outlook: row.outlook)
                        Text("\(index + 1)").foregroundStyle(.secondary)
                    }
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
}
#endif

/// Green = in, orange = play-in, red = relegation. Clear otherwise, to keep columns lined up.
private struct OutlookDot: View {
    let outlook: Standings.Outlook

    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
    }

    private var color: Color {
        switch outlook {
        case .qualifying: .green
        case .playIn: .orange
        case .relegation: .red
        case .none: .clear
        }
    }

    private var size: CGFloat {
        #if os(tvOS)
        14
        #else
        7
        #endif
    }
}

/// Explains the dots that appear in this card.
private struct Legend: View {
    let standings: Standings

    var body: some View {
        let shown = Set(standings.tables.flatMap(\.rows).map(\.outlook))
        let isEurope = standings.team.region == .europe
        let items: [(Standings.Outlook, String)] = [
            (.qualifying, isEurope ? "European place" : "In if the season ended today"),
            (.playIn, "Play-in"), (.relegation, "Relegation"),
        ].filter { shown.contains($0.0) }
        if !items.isEmpty {
            HStack(spacing: 16) {
                ForEach(items, id: \.1) { item in
                    HStack(spacing: 6) {
                        OutlookDot(outlook: item.0)
                        Text(item.1)
                    }
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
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
            if let status = standings.status {
                Text(status)
                    .font(.headline)
            }
            Text(standings.rule)
                .font(.caption)
                .foregroundStyle(.secondary)
            Legend(standings: standings)

            ForEach(standings.tables) { table in
                Text(table.placeSummary)
                    .font(.subheadline.bold())
                    .padding(.top, 8)
                #if os(tvOS)
                RemoteTable(standings: standings, table: table)
                #else
                CompactTable(columns: standings.columns, table: table)
                #endif
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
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
    }
}
