#if os(iOS)
import SwiftUI
import SwiftData

/// Runs one Trivia Night — builds the round-tagged mixed question list from the
/// plan, starts the engine in `.barTrivia` mode, then reuses the SAME play +
/// results views every other mode uses (the night is just a mixed question
/// stream). Solo / pass-and-play on one device, fully offline.
struct NightContainerView: View {
    let plan: NightPlan
    let category: TriviaCategory

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var recorded = false

    private var game: GameEngine { store.game }

    var body: some View {
        ZStack {
            Tidbits.Palette.bg.ignoresSafeArea()
            switch game.phase {
            case .idle, .loading:
                if game.loadFailed { loadError } else { loadingState }
            case .roundIntro:
                RoundIntroView(game: game, onQuit: close)
            case .playing, .reveal:
                GamePlayView(game: game, onQuit: close)
            case .finished:
                ResultsView(summary: game.summary, onPlayAgain: replay, onDone: close)
                    .onAppear(perform: persistIfNeeded)
            }
        }
        .task { if game.phase == .idle { await begin() } }
    }

    private func begin() async {
        let qs = await QuestionProvider.shared.nightQuestions(plan: plan, category: category)
        game.startNight(plan: plan, category: category, questions: qs)
    }

    private var loadingState: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large).tint(Tidbits.Palette.ink)
            Text("Setting up your night…")
                .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.inkSoft)
        }
    }

    private var loadError: some View {
        ContentUnavailableView {
            Label("Couldn't build the night", systemImage: "wifi.slash")
        } description: {
            Text("Some rounds need fresh data and we couldn't reach it. Check your connection and try again.")
        } actions: {
            Button("Try Again") { Task { await begin() } }
                .buttonStyle(ChunkyButtonStyle()).frame(maxWidth: 260)
            Button("Back") { close() }.tint(Tidbits.Palette.inkSoft)
        }
    }

    private func persistIfNeeded() {
        guard !recorded else { return }
        recorded = true
        RecordsStore.record(game.summary, in: modelContext)
    }

    private func replay() { recorded = false; Task { await begin() } }
    private func close() { game.quit(); dismiss() }
}

// MARK: - Round interstitial (owner: "rounds" must be FELT, not just a banner)

/// The beat between rounds of a solo/pass Trivia Night: what round is coming,
/// what kind of questions it holds, and how many — then an explicit start.
struct RoundIntroView: View {
    let game: GameEngine
    let onQuit: () -> Void

    @State private var confirmQuit = false

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Button(action: { if game.quitNeedsConfirm { confirmQuit = true } else { onQuit() } }) {
                    Image(systemName: "xmark").scaledFont(16, weight: .black)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .tint(Tidbits.Palette.ink)
                .accessibilityLabel("Quit game")
                Spacer()
            }
            // §14.5: the round's card scrolls at the largest text sizes; Start stays put.
            PinnedActionPage(spacing: 20) {
                if let round = game.introRound {
                    Text("ROUND \(game.currentRoundNumber) OF \(game.roundCount)")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft).kerning(1.5)
                    Image(systemName: round.kind.symbol)
                        .scaledFont(54, weight: .black)
                        .foregroundStyle(round.kind.accent)
                        .accessibilityHidden(true)
                    Text(round.kind.nightRoundTitle)
                        .scaledFont(34, weight: .black, design: .rounded)
                        .foregroundStyle(Tidbits.Palette.ink)
                        .multilineTextAlignment(.center)
                    // Classic's own line says "Ten questions", and a night's round is rarely ten.
                    Text("\(pluralized(round.count, "question")) · \(round.kind == .classic ? "Speed counts." : round.kind.blurb)")
                        .font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
                        .multilineTextAlignment(.center)
                }
            } actions: {
                Button {
                    withAnimation { game.startRound() }
                } label: {
                    Text("Start Round \(game.currentRoundNumber)").frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
            }
        }
        .padding(Tidbits.Metric.pad)
        .readableColumn(ReadableWidth.control)          // §13.6
        .background(Tidbits.Palette.bg.ignoresSafeArea())
        .transition(.opacity)
        .quitRoundAlert(isPresented: $confirmQuit, game: game, onQuit: onQuit)
    }
}

#endif
