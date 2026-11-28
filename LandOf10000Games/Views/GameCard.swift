import SwiftUI

struct GameCard: View {
    let game: Game

    var body: some View {
        WatchButton(game: game) {
            HStack(spacing: 16) {
                TeamLogo(url: game.opponentLogo, size: logoSize)

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(game.team.name) · \(game.team.sport)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
            .frame(maxWidth: .infinity, alignment: .leading)
            #if !os(tvOS)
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
        96
        #else
        48
        #endif
    }
}

struct LiveBadge: View {
    var body: some View {
        Label("Live", systemImage: "dot.radiowaves.left.and.right")
            .font(.subheadline.bold())
            .foregroundStyle(.red)
    }
}
