import SwiftUI

/// Every upcoming game for all teams, grouped by day. Selecting a game opens its streaming app.
struct CalendarView: View {
    let model: ScheduleModel

    var body: some View {
        NavigationStack {
            List {
                if model.isLoading && model.lastUpdated == nil {
                    ProgressView()
                }
                ForEach(model.gamesByDay, id: \.day) { day in
                    Section {
                        ForEach(day.games) { CalendarRow(game: $0) }
                    } header: {
                        Text(Self.title(for: day.day))
                    }
                }
                LoadErrorNote(model: model)
            }
            .navigationTitle("Calendar")
            #if os(iOS)
            .refreshable { await model.refresh() }
            #endif
        }
    }

    private static func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).month(.wide).day())
    }
}

private struct CalendarRow: View {
    let game: Game

    var body: some View {
        WatchButton(game: game) {
            HStack(spacing: 16) {
                Group {
                    if game.isLive {
                        Text("LIVE")
                            .font(.subheadline.bold())
                            .foregroundStyle(.red)
                    } else {
                        Text(game.date, format: .dateTime.hour().minute())
                            .font(.subheadline.monospacedDigit())
                    }
                }
                .frame(width: timeWidth, alignment: .leading)

                TeamLogo(url: game.opponentLogo, size: logoSize)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(game.team.name) \(game.matchup)")
                        .font(.headline)
                        .lineLimit(2)
                    Text(game.team.sport)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    WatchLine(game: game)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        #if !os(tvOS)
        .buttonStyle(.plain)
        #endif
    }

    private var timeWidth: CGFloat {
        #if os(tvOS)
        160
        #else
        68
        #endif
    }

    private var logoSize: CGFloat {
        #if os(tvOS)
        64
        #else
        32
        #endif
    }
}
