#if os(iOS)
import SwiftUI

/// End-of-game summary. Celebrates the score, then turns the recap into a
/// learning surface: every missed question is shown with its answer and
/// the fact, so the session ends with "now I know these."
struct ResultsView: View {
    let summary: GameSummary
    /// nil = replay not allowed (the Daily is play-once, R-DAILY-1).
    let onPlayAgain: (() -> Void)?
    let onDone: () -> Void
    /// Weak-Spot Arena only: how many true misses this round turned correct —
    /// the payoff headline (docs/CLUB-FEATURES-BUILD.md "Feature 1"). nil elsewhere.
    var weakSpotGapsClosed: Int? = nil
    @Environment(PlayerIdentityStore.self) private var identity
    @State private var showBoard = false

    private var hasLearning: Bool { !summary.missed.isEmpty || !nailed.isEmpty }

    /// Today's Daily (not an archive replay) feeds the global board.
    private var isTodayDaily: Bool { summary.mode == .daily && summary.dailyDay == nil }

    var body: some View {
        ScrollView {
            // §13.4: at two columns the score and what to do next stay on the left and
            // the facts to remember sit beside them, instead of a long scroll past the
            // learning to reach Play Again. One column keeps the phone order.
            AdaptiveColumns(spacing: 20, enabled: hasLearning) {
                scoreCard
                gapsClosedMoment
                statsRow
                gridCard
                if isTodayDaily { dailyBoardCTA }
                streakMoment
                if !summary.missed.isEmpty { recap.secondColumn() }
                if !nailed.isEmpty { nailedRecap.secondColumn() }   // L5 (charter): "how did you know that?"
                buttons
            }
            .pagePadding()
            .padding(.vertical, 24)
            .readableColumn(hasLearning ? ReadableWidth.twoColumns : ReadableWidth.column)
        }
        .background(Tidbits.Palette.bg.ignoresSafeArea())
        .task {
            if isTodayDaily {
                await identity.submitDailyBoard(summary: summary)
                await PushManager.shared.requestIfNeeded()   // ask with context, after a Daily
            }
        }
        .sheet(isPresented: $showBoard) {
            DailyBoardView(day: summary.playedDay ?? QuestionProvider.dayKey(), myScore: summary.score, myMarks: todayMarks)
        }
    }

    /// The player's 7-char hit string aligned to the shared pickDaily order (for the board's
    /// per-question row). Computed once here from the summary.
    private var todayMarks: String {
        // MUST match dailyQuestions' pick — the marks string is aligned to it.
        let rows = CorpusDatabase.shared.orderedIDsWithCategory(categoryID: "mixed")
        let qids = DailyPick.pickBalanced(ids: rows, day: summary.playedDay ?? QuestionProvider.dayKey(),
                                          categoryID: "mixed",
                                          count: GameMode.daily.questionCount)
        return DailyBoard.marks(answered: summary.answered, qids: qids)
    }

    /// "The whole world played today's set" — the invite into the global board.
    private var dailyBoardCTA: some View {
        Button { showBoard = true } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("The whole world played today's set")
                        .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    Text("See where you landed against everyone")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                }
                Spacer()
                Image(systemName: "globe").foregroundStyle(Tidbits.Palette.blue)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .chunkyCard(fill: Tidbits.Palette.blue.opacity(0.12))
        }
        .buttonStyle(.plain)
    }

    private var scoreCard: some View {
        VStack(spacing: 8) {
            Text(headline.uppercased())
                .font(Tidbits.TypeRamp.l2)
                .foregroundStyle(Tidbits.Palette.ink)
            Text("\(summary.score)")
                .scaledFont(64, weight: .black, design: .rounded)
                .foregroundStyle(Tidbits.Palette.ink)
                .contentTransition(.numericText())
            Text("\(summary.mode.title) · \(summary.category.name)")
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .chunkyCard(fill: summary.category.color.opacity(0.18))
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    /// Weak-Spot Arena's payoff — "you didn't just play, you got better."
    @ViewBuilder private var gapsClosedMoment: some View {
        if let n = weakSpotGapsClosed {
            VStack(spacing: 4) {
                Text("You closed \(n) gap\(n == 1 ? "" : "s")")
                    .scaledFont(22, weight: .black, design: .rounded)
                    .foregroundStyle(Tidbits.Palette.ink)
                Text(n > 0 ? "Turned a miss into a win" : "Nothing to close yet this round")
                    .font(Tidbits.TypeRamp.l5)
                    .foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .chunkyCard(fill: Tidbits.Palette.grape.opacity(0.18))
            .padding(.trailing, Tidbits.Metric.shadowOffset)
        }
    }

    private var statsRow: some View {
        ReflowStack(spacing: 12) {
            StatBox(value: "\(summary.correct)/\(summary.total)", label: "Correct", tint: Tidbits.Palette.mint)
            StatBox(value: "\(Int(summary.accuracy * 100))%", label: "Accuracy", tint: Tidbits.Palette.blue)
            StatBox(value: "\(summary.maxStreak)", label: "Best Streak", tint: Tidbits.Palette.coral)
        }
    }

    /// Spoiler-free run — answer dots (owner: more compelling than red/green
    /// squares). Circles read as "answers"; skips are distinct from misses.
    private var emojiGrid: String {
        summary.answered.map { a in
            a.chosenIndex == nil ? "⚫️" : (a.isCorrect ? "🟢" : "🔴")
        }.joined()
    }

    /// A proportional accuracy meter for the share — a visual the eye reads
    /// instantly, unlike a bare percentage.
    private var accuracyMeter: String {
        let filled = Int((summary.accuracy * 7).rounded())
        return String(repeating: "▰", count: filled) + String(repeating: "▱", count: 7 - filled)
    }

    /// L2: the cross-context day streak made visible — encouragement, never punishing
    /// (no countdowns / "streak dies!" anxiety; freezes shown as reassurance).
    @ViewBuilder private var streakMoment: some View {
        if let st = identity.profile?.streak, st.current >= 1 {
            VStack(spacing: 4) {
                Text("🔥 \(st.current)").scaledFont(44, weight: .black, design: .rounded).foregroundStyle(Tidbits.Palette.coralText)
                Text(st.current > 1 && st.current == st.longest ? "day streak · your best ever!" : "day streak")
                    .font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.ink)
                if st.freezes > 0 {
                    Text("🧊 \(st.freezes) freeze\(st.freezes == 1 ? "" : "s") banked — miss a day and this keeps your streak alive")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 16)
            .chunkyCard(fill: Tidbits.Palette.coral.opacity(0.12))
            .padding(.trailing, Tidbits.Metric.shadowOffset)
        }
    }

    private var gridCard: some View {
        VStack(spacing: 8) {
            Text(emojiGrid).scaledFont(26)
                .multilineTextAlignment(.center)
                .accessibilityLabel("\(summary.correct) of \(summary.total) answered correctly")
            Text("Spoiler-free — safe to share").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 16)
        .chunkyCard(fill: Tidbits.Palette.bgDeep).padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    /// L5 (charter): hard questions you answered right — invite the story + a conversation.
    private var nailed: [AnsweredQuestion] { summary.answered.filter { $0.isCorrect && $0.question.difficulty >= 4 } }

    private var nailedRecap: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Tough ones you nailed", systemImage: "sparkles")
                .font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            ForEach(nailed) { a in
                VStack(alignment: .leading, spacing: 6) {
                    Text(a.question.prompt).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    Text("You got it: \(a.question.correctAnswer)").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                    ShareLink(item: Self.howDidYouKnowText(a)) {
                        Label("How did you know that? · Share", systemImage: "square.and.arrow.up")
                            .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.blueText)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14).chunkyCard(fill: Tidbits.Palette.surface)
                .padding(.trailing, Tidbits.Metric.shadowOffset)
            }
        }
    }

    private var recap: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Tidbits to remember", systemImage: "brain.head.profile")
                .font(Tidbits.TypeRamp.l2)
                .foregroundStyle(Tidbits.Palette.ink)
            ForEach(summary.missed) { miss in
                VStack(alignment: .leading, spacing: 5) {
                    Text(miss.question.prompt)
                        .font(Tidbits.TypeRamp.l3)
                        .foregroundStyle(Tidbits.Palette.ink)
                    Text("Answer: \(miss.question.correctAnswer)")
                        .font(Tidbits.TypeRamp.l5)
                        .foregroundStyle(Tidbits.Palette.inkSoft)
                    if !miss.question.explanation.isEmpty {
                        Text(miss.question.explanation)
                            .font(Tidbits.TypeRamp.l5)
                            .foregroundStyle(Tidbits.Palette.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .chunkyCard(fill: Tidbits.Palette.surface)
                .padding(.trailing, Tidbits.Metric.shadowOffset)
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 12) {
            ShareLink(item: shareText) {
                Label("Share Score", systemImage: "square.and.arrow.up")
                    .font(Tidbits.TypeRamp.l3)
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(Pop.blue.on)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: Tidbits.Metric.radius).fill(Tidbits.Palette.blue))
                    .overlay(RoundedRectangle(cornerRadius: Tidbits.Metric.radius).strokeBorder(Tidbits.Palette.border, lineWidth: 3))
            }
            if let onPlayAgain {
                Button("Play Again", action: onPlayAgain)
                    .buttonStyle(ChunkyButtonStyle())
            }
            Button("Done", action: onDone)
                .font(Tidbits.TypeRamp.l3)
                .foregroundStyle(Tidbits.Palette.inkSoft)
                .padding(.top, 2)
        }
        .padding(.trailing, Tidbits.Metric.shadowOffset)
        .padding(.top, 4)
    }

    private var headline: String {
        switch summary.accuracy {
        case 1: return "Flawless!"
        case 0.8...: return "Brilliant"
        case 0.5..<0.8: return "Nicely done"
        default: return "Good run"
        }
    }

    /// The conversation-starter share for a nailed question, carrying the canonical
    /// `/item/{id}` twin (DEEP_LINKS.md) — without it the recipient gets a fact they
    /// can't follow anywhere, which is the opposite of the door-out this app is for.
    static func howDidYouKnowText(_ a: AnsweredQuestion) -> String {
        let line = "I knew \"\(a.question.prompt)\" on Tidbits Trivia — it's \(a.question.correctAnswer). How did YOU know that? 🧠"
        guard let url = QuizSharing.itemURL(for: a.question.id) else { return line }
        return "\(line)\n\(url.absoluteString)"
    }

    private var shareText: String {
        let pct = Int(summary.accuracy * 100)
        let header = summary.mode == .daily ? "🧠 Tidbits Daily — \(summary.playedDay ?? QuestionProvider.dayKey())" : "🧠 Tidbits — \(summary.mode.title)"
        let day = identity.profile?.streak.current ?? 0
        let streak = day >= 2 ? "\n🔥 \(day)-day streak" : (summary.maxStreak >= 3 ? "\n🔥 Best run \(summary.maxStreak)" : "")
        return "\(header)\n\(summary.score) pts · \(summary.correct)/\(summary.total)\n\(accuracyMeter) \(pct)%\n\(emojiGrid)\(streak)\nPlay at https://tidbitstrivia.com"
    }
}

struct StatBox: View {
    let value: String
    let label: String
    let tint: Color
    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .scaledFont(24, weight: .black, design: .rounded)
                .foregroundStyle(Tidbits.Palette.ink)
            Text(label.uppercased())
                .scaledFont(11, weight: .bold, design: .rounded)
                .foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .chunkyCard(fill: tint.opacity(0.18))
        .padding(.trailing, Tidbits.Metric.shadowOffset)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}
#endif
