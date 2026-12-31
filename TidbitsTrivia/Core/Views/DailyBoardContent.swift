import SwiftUI

/// The Daily's global board, rendered (docs/DAILY-BOARD-CONTRACT.md). Shared across iOS,
/// macOS, and tvOS — pure SwiftUI, no platform chrome, so each platform supplies its own
/// presentation wrapper (sheet + Done). Reads the static JSON the hourly cron publishes
/// (free/cacheable, never RTDB); computes the percentile locally from the histogram.
struct DailyBoardContent: View {
    let day: String
    let myScore: Int
    let myMarks: String        // 7-char "0/1", pickDaily-aligned

    @State private var board: DailyBoard.Board?
    @State private var loaded = false

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                scoreCard
                if !loaded {
                    ProgressView().padding(.top, 40)
                } else if let board, board.n > 0 {
                    standing(board)
                    perQuestion(board)
                    topBoard(board)
                } else {
                    emptyState
                }
            }
            .padding(.horizontal, Tidbits.Metric.pad)
            .padding(.vertical, 24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Tidbits.Palette.bg)
        .task {
            board = await DailyBoard.results(day: day)
            loaded = true
        }
    }

    /// The day as a person writes it: the key itself ("2026-06-16") stood on the card.
    static func dayLabel(_ day: String) -> String {
        let key = DateFormatter()
        key.locale = Locale(identifier: "en_US_POSIX")
        key.dateFormat = "yyyy-MM-dd"
        guard let date = key.date(from: day) else { return day }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }

    private var scoreCard: some View {
        VStack(spacing: 8) {
            Text("DAILY · \(Self.dayLabel(day))").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            Text("\(myScore)").scaledFont(56, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
            Text("everyone played the same set today")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 20)
        .chunkyCard(fill: Tidbits.Palette.blue.opacity(0.12))
    }

    @ViewBuilder private func standing(_ board: DailyBoard.Board) -> some View {
        if let pct = DailyBoard.percentile(hist: board.hist, myScore: myScore) {
            VStack(spacing: 2) {
                Text("\(pct)%").scaledFont(44, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.ink)
                Text("you beat \(pct)% of \(board.n.formatted()) players today")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func perQuestion(_ board: DailyBoard.Board) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How the world did").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            ForEach(Array(board.perQ.enumerated()), id: \.offset) { i, rate in
                HStack(spacing: 10) {
                    Circle().fill(mark(i) == "1" ? Tidbits.Palette.mint : mark(i) == "0" ? Tidbits.Palette.coral : Tidbits.Palette.inkSoft)
                        .frame(width: 14, height: 14)
                        .accessibilityLabel(mark(i) == "1" ? "You got it" : mark(i) == "0" ? "You missed it" : "")
                    Text("Question \(i + 1)").font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.ink)
                    Spacer()
                    Text("\(Int((rate * 100).rounded()))% got it")
                        .font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                .padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).chunkyCard()
    }

    private func topBoard(_ board: DailyBoard.Board) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's top").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            ForEach(Array(board.top.prefix(20).enumerated()), id: \.offset) { i, r in
                HStack(spacing: 10) {
                    Text("\(i + 1)").font(Tidbits.TypeRamp.l6)
                        .foregroundStyle(i == 0 ? Tidbits.Palette.ink : Tidbits.Palette.inkSoft)
                        .frame(minWidth: 26, alignment: .leading)
                    Text(r.name).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink).lineLimit(2)
                    if i == 0 {
                        Text("TOP").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.coralText)
                    }
                    Spacer()
                    Text("\(r.score)").font(Tidbits.TypeRamp.l6).foregroundStyle(Tidbits.Palette.ink)
                }
                .padding(.vertical, 6).padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tidbits.Palette.bgDeep))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text("You're among the first today.").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
            Text("The global board refreshes every hour — check back to see where you landed.")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(16).chunkyCard()
    }

    private func mark(_ i: Int) -> Character {
        i < myMarks.count ? Array(myMarks)[i] : "?"
    }
}
