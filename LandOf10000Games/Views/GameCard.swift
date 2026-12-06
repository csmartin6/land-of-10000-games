import SwiftUI

struct GameCard: View {
    let game: Game

    var body: some View {
        WatchButton(game: game) {
            HStack(spacing: 16) {
                Matchup(game: game, logoSize: logoSize)

                VStack(alignment: .leading, spacing: 4) {
                    SportLabel(team: game.team, competition: game.competitionLabel)
                    Text(game.matchup)
                        .font(.headline)
                        .lineLimit(2)
                    if game.isLive {
                        LiveBadge()
                    } else {
                        Text(game.date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
                            .font(.subheadline)
                    }
                    WatchLine(game: game)
                }
                Spacer(minLength: 0)
            }
            .padding()
            #if os(tvOS)
            .frame(maxWidth: .infinity, minHeight: 270, alignment: .leading) // even rows
            #else
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            #endif
        }
        #if os(tvOS)
        .buttonStyle(.card)
        #else
        .buttonStyle(.plain)
        #endif
    }

    private var logoSize: CGFloat {
        #if os(tvOS)
        80
        #else
        40
        #endif
    }
}

/// Followed team's logo, "vs"/"@", opponent's logo.
struct Matchup: View {
    let game: Game
    let logoSize: CGFloat

    var body: some View {
        HStack(spacing: logoSize * 0.15) {
            TeamLogo(url: game.teamLogo, size: logoSize)
            Text(game.isHome ? "vs" : "@")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            TeamLogo(url: game.opponentLogo, size: logoSize)
        }
    }
}

/// Sport icon + "Vikings · NFL" (or the game's cup/European competition).
struct SportLabel: View {
    let team: Team
    var competition: String? = nil

    var body: some View {
        Label("\(team.name) · \(competition ?? team.sport)", systemImage: team.sportSymbol)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}

struct LiveBadge: View {
    var body: some View {
        Label("Live", systemImage: "dot.radiowaves.left.and.right")
            .font(.subheadline.bold())
            .foregroundStyle(.red)
    }
}
