#if os(iOS)
import SwiftUI

/// The live question screen. Observes the shared GameEngine and renders
/// the current question, answer choices, and — after answering — the
/// "learn the fact" reveal that turns every miss (and hit) into a
/// curiosity door (the learning-orientation mandate).
struct GamePlayView: View {
    let game: GameEngine
    /// Non-nil in a networked Trivia Night (Decision 033): the host gets the
    /// reveal + advance controls; a joiner's reveal is held until the host reveals.
    /// nil for solo / pass-and-play — the view behaves exactly as before.
    var live: LiveNight? = nil
    /// Non-nil in a Play-vs-CPU match (Decision 038): a compact standings
    /// strip rides the top and each reveal shows what the bot did.
    var versus: BotMatch? = nil
    /// Marathon only: how many questions were already answered in EARLIER
    /// sessions — added to `game.index` so the HUD shows the true position
    /// out of 200, not this session's local (resumed-slice) index. nil elsewhere.
    var marathonOffset: Int? = nil
    let onQuit: () -> Void
    @FocusState private var enumFocused: Bool
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// §14.4: widths that hold text grow with it.
    @ScaledMetric(relativeTo: .body) private var rankWidth: CGFloat = 22
    @ScaledMetric(relativeTo: .footnote) private var nameChipFloor: CGFloat = 110
    /// The room this screen has, and where the fold crosses the columns (iOS-DESIGN §13.5).
    @State private var room: CGSize = .zero
    @State private var topInset: CGFloat = 44
    @State private var fold: ClosedRange<CGFloat>?
    @State private var barFold: ClosedRange<CGFloat>?

    /// §13.5: the question beside its answers when the window is regular width and wider
    /// than tall (the open iPhone Duo in landscape, an iPad on its side). A tall window,
    /// however wide, reads top to bottom.
    private var twoColumns: Bool {
        ReadableWidth.allowsTwoColumns(hSize: hSize, width: room.width, typeSize: typeSize) && room.width > room.height
    }
    private var columnCap: CGFloat { twoColumns ? ReadableWidth.twoColumns : ReadableWidth.column }
    private var hPad: CGFloat { hSize == .regular ? 24 : Tidbits.Metric.pad }

    @State private var confirmQuit = false

    var body: some View {
        VStack(spacing: 0) {
            if let live { NightRoomStrip(live: live).readableColumn(columnCap) }
            if let versus { VersusStrip(match: versus, game: game, cap: columnCap) }
            hud
            if let q = game.current {
                ScrollViewReader { scroll in
                ScrollView {
                    // ONE layout in every window (§13.3): the question side and the answer
                    // side keep their identity across a fold, so a typed answer, a focused
                    // field and the scroll offset survive it.
                    ColumnsLayout(twoColumns: twoColumns, spacing: 18, fold: twoColumns ? fold : nil) {
                        VStack(spacing: 18) {
                            if game.mode == .barTrivia, let round = game.currentRound { roundBanner(round) }
                            if let img = q.imageURL { pictureHeader(img) }
                            QuestionCard(question: q)
                            if game.mode == .weakSpot, let reason = game.weakSpotReasons[q.id] { weakSpotReasonCaption(reason) }
                            if game.mode == .sweep { sweepGrid }
                        }
                        VStack(spacing: 18) {
                            if game.mode == .stake && game.phase == .playing { stakeSelector }
                            if let spec = q.enumerate { enumeratePanel(spec) }
                            else if q.accepted != nil { typeAnswerPanel() }
                            else if let m = q.matching { matchingPanel(m) }
                            else if q.ordering != nil { orderingPanel() }
                            else if let spec = q.closest { closestPanel(spec) }
                            else { answers(for: q) }
                            // Networked night: the answer is HELD behind a "waiting for
                            // the host" beat until the host reveals (so no one sees the
                            // answer early); then everyone reveals + sees the standings.
                            if game.phase == .reveal {
                                if game.awaitingReveal { lockedBeat }
                                else {
                                    reveal(for: q).id("reveal")
                                    if let live { NightStandingsCard(live: live) }
                                    if let versus { VersusRevealCard(match: versus) }
                                }
                            }
                        }
                        .secondColumn()
                    }
                    .readsFold($fold)
                    .padding(.horizontal, hPad)
                    .padding(.bottom, 24)
                    .readableColumn(columnCap)          // §2.2a — not a stretched phone layout on iPad
                    // Stable per-question identity so the prompt AND the four
                    // option buttons swap as ONE atomic subtree on advance —
                    // not an in-place diff that mutates the reused buttons a
                    // frame before/after the prompt (the "text loads after the
                    // buttons / options don't match the last question" jank).
                    .id(game.index)
                }
                .scrollBounceBehavior(.basedOnSize)
                // Bring the reveal into view when it appears. Found by reading a
                // rendered Match Up round: with four pairs, four value chips and a
                // four-line explanation, the last line of the payoff sat behind
                // the Next bar until the player thought to scroll. The reveal is
                // the point of the mode; it should not have to be hunted for.
                .onChange(of: game.phase) { _, phase in
                    guard phase == .reveal, !game.awaitingReveal else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
                        scroll.scrollTo("reveal", anchor: .bottom)
                    }
                }
            }
            }
            Spacer(minLength: 0)
            if let live {
                if live.role == .host { bottomBar { hostControlBar(live) } }   // joiners just follow the host
            } else if game.phase == .reveal {
                bottomBar { nextBar }
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
        .background(
            Tidbits.Palette.bg.ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        )
        .onAppear { GameCenterManager.shared.setAccessPointActive(false) }
        .onDisappear { GameCenterManager.shared.setAccessPointActive(true) }
        .task {
            // Screenshot/CI autopilot — no-op unless TIDBITS_AUTOPILOT=1. Disabled
            // in a networked night (the host paces it; autopilot would fight that).
            guard DebugHooks.autopilot, live == nil else { return }
            // A step budget parks the app on a chosen phase for a screenshot
            // (docs/STORE-SCREENSHOTS.md §2); nil runs the round to completion.
            var stepsLeft = DebugHooks.autopilotSteps
            while game.phase != .finished && game.phase != .idle {
                if let n = stepsLeft, n <= 0 { return }
                try? await Task.sleep(for: .seconds(DebugHooks.autopilotDelay))
                if stepsLeft != nil { stepsLeft! -= 1 }
                switch game.phase {
                case .playing:
                    // Shape-driven so it also drives a Trivia Night (mixed shapes).
                    //
                    // With TIDBITS_AUTOPILOT_CORRECT these actually SOLVE the
                    // board first. They used to submit whatever was on screen —
                    // an untouched slider, a shuffled list, no links at all — so
                    // Closest Call, In Order and Match Up rendered their
                    // everything-is-wrong state on every single question. A
                    // rendered marathon watching four of fourteen modes lose on
                    // purpose is watching the wrong thing.
                    if let spec = game.current?.closest {
                        if DebugHooks.autopilotCorrect { game.setGuess(spec.answer) }
                        game.submitGuess(); break
                    }
                    if let order = game.current?.ordering {
                        if DebugHooks.autopilotCorrect {
                            // `moveOrderItem` is all a player has, so sort through it.
                            for target in order.indices {
                                guard let at = game.currentOrder.firstIndex(of: order[target]) else { continue }
                                var pos = at
                                while pos > target { game.moveOrderItem(pos, up: true); pos -= 1 }
                            }
                        }
                        game.submitOrder(); break
                    }
                    if let m = game.current?.matching {
                        if DebugHooks.autopilotCorrect {
                            for (i, want) in m.values.enumerated() {
                                guard let v = game.matchValues.firstIndex(of: want) else { continue }
                                game.selectMatchKey(i)
                                game.assignMatchValue(v)
                            }
                        }
                        game.submitMatch(); break
                    }
                    if game.current?.accepted != nil { game.typedText = game.current?.correctAnswer ?? ""; game.submitText(); break }
                    if game.current?.enumerate != nil {
                        let names = game.current?.enumerate?.displayNames ?? []
                        // Naming three of nine and stopping is a screenshot pose,
                        // not a playthrough — a correct run fills the set.
                        let target = DebugHooks.autopilotCorrect ? names.count : 3
                        if game.enumNamed.count < target, names.indices.contains(game.enumNamed.count) {
                            game.submitEnumGuess(names[game.enumNamed.count])
                        } else { game.finishEnum() }
                        break
                    }
                    if game.mode == .stake && game.currentStake == 0,
                       let tier = game.stakeTiers.first(where: { $0.remaining > 0 }) { game.setStake(tier.value) }
                    // Option 0 is the harness default; the store scorecard needs a real score.
                    game.submit(DebugHooks.autopilotCorrect ? (game.current?.correctIndex ?? 0) : 0)
                case .reveal:  game.advance()
                default:       break
                }
            }
        }
        .quitRoundAlert(isPresented: $confirmQuit, game: game, onQuit: onQuit)
    }

    // MARK: HUD

    private var hud: some View {
        VStack(spacing: 10) {
            HStack {
                Button(action: { if game.quitNeedsConfirm { confirmQuit = true } else { onQuit() } }) {
                    Image(systemName: "xmark")
                        .scaledFont(16, weight: .black)
                        .foregroundStyle(Tidbits.Palette.ink)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Tidbits.Palette.surface))
                        .overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                        // §14.6: a 44pt target around the 38pt sticker, without moving it.
                        .padding(3).contentShape(Rectangle()).padding(-3)
                }
                .accessibilityLabel("Quit game")
                Spacer()
                StreakPill(streak: game.streak)
                Spacer()
                ScorePill(score: game.score)
            }
            ClockBar(remaining: game.remaining,
                     budget: game.displayClockBudget,
                     tint: game.mode.accent,
                     label: progressLabel)
        }
        .padding(.horizontal, hPad)
        // §13.7: with no status bar above it (the open iPhone Duo in landscape puts it
        // in the side strip) the quit button would sit in the display's rounded corner.
        .padding(.top, topInset < 12 ? 14 : 6)
        .padding(.bottom, 12)
        .readableColumn(columnCap)          // §2.2a — the HUD tracks the content column
        // §14.3: the HUD is a dense strip above the question; past AX2 it would take
        // the screen the question needs. VoiceOver reads it in full regardless.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// The Next / host bar under the answer column (§13.5), at the same margins and cap
    /// as the content so it lines up with the column above it.
    private func bottomBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        ColumnsLayout(twoColumns: twoColumns, spacing: 0, fold: twoColumns ? barFold : nil) {
            Color.clear.frame(height: 0)
            bar().secondColumn()
        }
        .readsFold($barFold)
        .padding(.horizontal, hPad)
        .padding(.bottom, 16)
        .readableColumn(columnCap)
    }

    private var progressLabel: String {
        switch game.mode {
        case .timeAttack, .survival: return "#\(game.index + 1)"
        case .marathon:
            let offset = marathonOffset ?? 0
            return "\(offset + game.index + 1) / \(offset + game.questions.count)"
        default: return "\(game.index + 1) / \(game.questions.count)"
        }
    }

    /// Weak-Spot Arena's "why you're seeing this" — transparency by
    /// construction, never an opaque model (docs/CLUB-FEATURES-BUILD.md).
    private func weakSpotReasonCaption(_ reason: String) -> some View {
        Text(reason)
            .font(Tidbits.TypeRamp.l5)
            .foregroundStyle(Tidbits.Palette.grapeText)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Trivia Night round banner

    /// The "ROUND 2 of 5 · PICTURE ROUND" chapter marker — the round is the unit
    /// of pacing in a real pub quiz; one dot per round, the current one filled.
    private func roundBanner(_ round: NightRound) -> some View {
        HStack(spacing: 10) {
            Image(systemName: round.symbol)
                .scaledFont(16, weight: .black)
                .foregroundStyle(game.mode.pop.on)
                .frame(width: 38, height: 38)
                .background(Circle().fill(game.mode.accent))
                .overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
            VStack(alignment: .leading, spacing: 2) {
                Text("ROUND \(game.currentRoundNumber) OF \(game.roundCount)")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                Text(round.title.uppercased())
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
            }
            Spacer()
            HStack(spacing: 5) {
                ForEach(0..<game.roundCount, id: \.self) { i in
                    Circle()
                        .fill(i == game.currentRoundNumber - 1 ? game.mode.accent : Tidbits.Palette.surface)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 1.5))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    // MARK: Answers

    private func answers(for q: Question) -> some View {
        VStack(spacing: 12) {
            ForEach(Array(q.options.enumerated()), id: \.offset) { idx, option in
                AnswerButton(
                    text: option,
                    state: answerState(idx: idx, q: q),
                    action: { game.submit(idx) }
                )
                // Stake mode: you must commit a confidence chip before answering.
                .disabled(game.phase != .playing || (game.mode == .stake && game.currentStake == 0))
            }
        }
    }

    // MARK: Stake selector

    private var stakeSelector: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(game.currentStake == 0 ? "How sure are you?" : "Staked: \(game.stakeLabel)")
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
            ReflowStack(spacing: 10) {
                ForEach(game.stakeTiers) { tier in
                    StakeChip(tier: tier,
                              selected: game.currentStake == tier.value,
                              action: { game.setStake(tier.value) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    // MARK: Type-the-answer

    private func typeAnswerPanel() -> some View {
        let live = game.phase == .playing
        return VStack(spacing: 12) {
            TextField("Type your answer…", text: Binding(get: { game.typedText }, set: { game.typedText = $0 }))
                .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                .autocorrectionDisabled().textInputAutocapitalization(.words)
                .submitLabel(.done).onSubmit { game.submitText() }
                .padding(14)
                .chunkyCard(fill: Tidbits.Palette.surface)
                .padding(.trailing, Tidbits.Metric.shadowOffset)
                .disabled(!live)
            if live {
                Button("Submit") { game.submitText() }
                    .buttonStyle(ChunkyButtonStyle(fill: game.mode.accent, textColor: game.mode.pop.on))
                    .disabled(game.typedText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: Enumeration (Q8) — name as many as you can

    private func enumeratePanel(_ spec: EnumSpec) -> some View {
        let live = game.phase == .playing
        let cols = [GridItem(.adaptive(minimum: min(nameChipFloor, 300)), spacing: 8)]
        return VStack(spacing: 12) {
            HStack {
                Text("\(game.enumFilled.count) / \(spec.total)")
                    .font(Tidbits.TypeRamp.l2.monospacedDigit())
                    .foregroundStyle(game.mode.accent)
                Spacer()
                if live {
                    Button("Done") { enumFocused = false; game.finishEnum() }
                        .font(Tidbits.TypeRamp.l5)
                        .foregroundStyle(Tidbits.Palette.inkSoft)
                }
            }
            if live {
                TextField("Name one…", text: Binding(get: { game.typedText }, set: { game.typedText = $0 }))
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    .autocorrectionDisabled().textInputAutocapitalization(.words)
                    .submitLabel(.next).focused($enumFocused)
                    .onSubmit { game.submitEnumGuess(game.typedText); enumFocused = true }
                    .padding(14)
                    .chunkyCard(fill: game.enumLastHit ? game.mode.accent.opacity(0.2) : Tidbits.Palette.surface)
                    .padding(.trailing, Tidbits.Metric.shadowOffset)
                    .onAppear { enumFocused = true }
            }
            if !game.enumNamed.isEmpty {
                LazyVGrid(columns: cols, alignment: .leading, spacing: 8) {
                    ForEach(game.enumNamed, id: \.self) { name in
                        Text(name)
                            .font(Tidbits.TypeRamp.l5).lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8).padding(.horizontal, 6)
                            .background(RoundedRectangle(cornerRadius: 10).fill(game.mode.accent.opacity(0.18)))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(game.mode.accent, lineWidth: 2))
                            .foregroundStyle(Tidbits.Palette.ink)
                    }
                }
            }
        }
    }

    // MARK: Matching

    private func matchingPanel(_ m: MatchSpec) -> some View {
        let live = game.phase == .playing
        let cols = Array(repeating: GridItem(.flexible(), spacing: 8),
                         count: typeSize.isAccessibilitySize ? 1 : 2)
        return VStack(spacing: 12) {
            VStack(spacing: 8) {
                ForEach(Array(m.keys.enumerated()), id: \.offset) { i, key in
                    let matched = game.matchedValue(forKey: i)
                    // Same partial-credit rule as ordering: at reveal, say which pairs were
                    // right and what the right answer was, rather than leaving the player to
                    // diff their own grid against the explanation.
                    let graded = !live
                    let truth = i < m.values.count ? m.values[i] : nil
                    let right = graded && matched != nil && matched == truth
                    let row = HStack {
                        // The key and its value share a line until the text is too large
                        // for both; then the value sits under its key (§14.4).
                        ReflowStack(spacing: 8, columnAt: .accessibility1, columnAlignment: .leading) {
                        Text(key).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if graded && !right, let truth {
                            Text(truth).font(Tidbits.TypeRamp.l5)
                                .foregroundStyle(Tidbits.Palette.coralText)
                        } else {
                            Text(matched ?? "tap a value →").font(Tidbits.TypeRamp.l5)
                                .foregroundStyle(matched != nil ? Tidbits.Palette.ink : Tidbits.Palette.inkSoft)
                        }
                        }
                        if graded {
                            Text(right ? "✓" : "✕")
                                .scaledFont(15, weight: .black, design: .rounded)
                                .foregroundStyle(right ? Tidbits.Palette.mint : Tidbits.Palette.coral)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .chunkyCard(fill: graded ? (right ? Tidbits.Palette.mint.opacity(0.22)
                                                      : Tidbits.Palette.coral.opacity(0.18))
                                : (game.matchSelectedKey == i ? game.mode.accent.opacity(0.22)
                                                              : Tidbits.Palette.surface))
                    .padding(.trailing, Tidbits.Metric.shadowOffset)
                    // Only a Button while playing. A DISABLED button dims its whole content,
                    // which turned the graded tint muddy brown and the key text grey — the
                    // feedback was there but unreadable.
                    if live {
                        Button { game.selectMatchKey(i) } label: { row }.buttonStyle(.plain)
                    } else {
                        row
                    }
                }
            }
            LazyVGrid(columns: cols, spacing: 8) {
                ForEach(Array(game.matchValues.enumerated()), id: \.offset) { j, val in
                    let used = game.matchAssign.contains(j)
                    Button { game.assignMatchValue(j) } label: {
                        // Horizontal padding is what makes a long value WRAP instead of
                        // filling the chip edge to edge: with none, "Corneliu Zelea
                        // Codreanu" rendered as one line touching the 2.5pt border on
                        // both sides while "Charles XIV John of Sweden" wrapped cleanly.
                        // The key rows above always had .horizontal 14; only the value
                        // chips were missing it.
                        Text(val).scaledFont(15, weight: .bold)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 10).padding(.vertical, 12)
                            .foregroundStyle(Tidbits.Palette.ink)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Tidbits.Palette.bgDeep))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                            .opacity(used ? 0.35 : 1)
                    }
                    .buttonStyle(.plain).disabled(!live || used)
                }
            }
            if live {
                Button("Submit") { game.submitMatch() }
                    .buttonStyle(ChunkyButtonStyle(fill: game.mode.accent, textColor: game.mode.pop.on))
            }
        }
    }

    // MARK: Ordering

    private func orderingPanel() -> some View {
        let live = game.phase == .playing
        // The correct rank of each item, so the reveal can say WHICH ones were misplaced.
        // Ordering is partial-credit; without this the player is handed a score and their own
        // unmarked list, and has to diff it against the explanation by eye to learn anything.
        let rank: [String: Int] = game.current?.ordering.map {
            Dictionary(uniqueKeysWithValues: $0.enumerated().map { ($0.element, $0.offset) })
        } ?? [:]
        return VStack(spacing: 10) {
            ForEach(Array(game.currentOrder.enumerated()), id: \.element) { idx, item in
                let correctIdx = rank[item]
                let placed = !live && correctIdx != nil
                let right = placed && correctIdx == idx
                // §14.4: at the accessibility sizes the mark and the move buttons drop
                // under the item, so the item keeps the row's width instead of breaking
                // mid-word beside them.
                ReflowStack(spacing: 10, columnAt: .accessibility1, columnAlignment: .trailing) {
                HStack(spacing: 10) {
                    Text("\(idx + 1)").scaledFont(16, weight: .black, design: .rounded)
                        .foregroundStyle(Tidbits.Palette.inkSoft).frame(width: rankWidth)
                    Text(item).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .orderingRowAccessibility(
                    item: item, index: idx, count: game.currentOrder.count,
                    result: placed ? (right ? "correct" : "belongs at position \(correctIdx! + 1)") : nil,
                    move: live ? { up in game.moveOrderItem(idx, up: up) } : nil)
                HStack(spacing: 10) {
                    if placed {
                        // Right where it belongs, or the position it should have taken.
                        Text(right ? "✓" : "→ \(correctIdx! + 1)")
                            .scaledFont(15, weight: .black, design: .rounded)
                            .foregroundStyle(right ? Tidbits.Palette.mint : Tidbits.Palette.coral)
                            .accessibilityHidden(true)   // said by the row's label
                    }
                    if live {
                        // §14.6: 44pt targets, named for VoiceOver.
                        Button { game.moveOrderItem(idx, up: true) } label: {
                            Image(systemName: "chevron.up").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .padding(.vertical, -10)   // the target, not the row, grows
                        .padding(.horizontal, -6)
                        .disabled(idx == 0)
                        .accessibilityLabel("Move \(item) up")
                        Button { game.moveOrderItem(idx, up: false) } label: {
                            Image(systemName: "chevron.down").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .padding(.vertical, -10)
                        .padding(.horizontal, -6)
                        .disabled(idx == game.currentOrder.count - 1)
                        .accessibilityLabel("Move \(item) down")
                    }
                }
                .scaledFont(17, weight: .bold)
                .glyphGrowthCap()
                }
                .foregroundStyle(Tidbits.Palette.ink)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .chunkyCard(fill: placed ? (right ? Tidbits.Palette.mint.opacity(0.22)
                                                  : Tidbits.Palette.coral.opacity(0.18))
                                         : Tidbits.Palette.surface)
                .padding(.trailing, Tidbits.Metric.shadowOffset)
            }
            if live {
                Button("Submit Order") { game.submitOrder() }
                    .buttonStyle(ChunkyButtonStyle(fill: game.mode.accent,
                                                   textColor: game.mode.pop.on))
            }
        }
    }

    // MARK: Closest Call slider

    private func closestFmt(_ v: Double, _ spec: ClosestSpec) -> String {
        let n = Int(v.rounded())
        // Years (no unit) read without a thousands separator; sized units keep it.
        if spec.unit.isEmpty { return String(n) }
        let s = abs(n) >= 1000 ? n.formatted(.number.grouping(.automatic)) : String(n)
        return "\(s) \(spec.unit)"
    }

    private func closestPanel(_ spec: ClosestSpec) -> some View {
        let live = game.phase == .playing
        return VStack(spacing: 14) {
            Text(closestFmt(game.currentGuess, spec))
                .scaledFont(42, weight: .black, design: .rounded)
                .foregroundStyle(Tidbits.Palette.ink)
                .contentTransition(.numericText())
            Slider(value: Binding(get: { game.currentGuess }, set: { game.setGuess($0) }),
                   in: spec.min...spec.max, step: spec.step)
                .tint(game.mode.accent)
                .disabled(!live)
            HStack {
                Text(closestFmt(spec.min, spec)).font(Tidbits.TypeRamp.l5)
                Spacer()
                Text(closestFmt(spec.max, spec)).font(Tidbits.TypeRamp.l5)
            }
            .foregroundStyle(Tidbits.Palette.inkSoft)
            if live {
                Button("Lock In") { game.submitGuess() }
                    .buttonStyle(ChunkyButtonStyle(fill: game.mode.accent,
                                                   textColor: game.mode.pop.on))
            }
        }
        .padding(16)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    // MARK: Picture ID header

    /// The image to identify (Picture mode). `.fit` inside a fixed-height frame —
    /// never fill-in-an-infinite-frame (the layout-blowup gotcha). Async with a
    /// loading + failure fallback (the image needs the network; the bundled
    /// corpus stays offline for every other mode).
    private func pictureHeader(_ url: URL) -> some View {
        AsyncImage(url: url, transaction: .init(animation: .easeOut(duration: 0.2))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fit)
            case .failure:
                VStack(spacing: 6) {
                    Image(systemName: "photo").scaledFont(34, weight: .bold)
                    Text("Couldn't load the image").font(Tidbits.TypeRamp.l5)
                }.foregroundStyle(Tidbits.Palette.inkSoft).frame(maxWidth: .infinity)
            default:
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .frame(height: pictureHeight)
        .frame(maxWidth: .infinity)
        .background(Tidbits.Palette.bgDeep)
        .clipShape(RoundedRectangle(cornerRadius: Tidbits.Metric.radius, style: .continuous))
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    /// §13.6: the picture gives up height in a short window so the answers stay on the
    /// first screen (the closed iPhone Duo is shorter than any other iPhone), and takes
    /// more beside the answers at two columns. 220 on a full-height phone, as before.
    private var pictureHeight: CGFloat {
        guard room.height > 0 else { return 220 }
        return twoColumns ? min(360, max(180, room.height - 330))
                          : min(220, max(120, room.height - 520))
    }

    // MARK: Sweep fill-grid

    /// The persistent "set" scoreboard — one cell per question. Filled green
    /// (hit) / coral (miss) as you go, the current cell outlined, the rest dim.
    /// The grid IS the progress indicator and the reward (Sporcle's 37/45).
    private var sweepGrid: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 7), count: 6)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Set: \(game.score) / \(game.questions.count)")
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
            LazyVGrid(columns: cols, spacing: 7) {
                ForEach(0..<game.questions.count, id: \.self) { i in
                    let answered = i < game.answered.count
                    let hit = answered && game.answered[i].isCorrect
                    let current = i == game.index
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(answered ? (hit ? Tidbits.Palette.mint : Tidbits.Palette.coral)
                                       : Tidbits.Palette.surface)
                        .frame(height: 16)
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Tidbits.Palette.border,
                                          lineWidth: current ? 2.5 : 1.5))
                        .opacity(answered || current ? 1 : 0.45)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    private func answerState(idx: Int, q: Question) -> AnswerButton.State {
        // Hold the reveal in a host-paced night until the host reveals.
        guard game.phase == .reveal, !game.awaitingReveal else { return .idle }
        if idx == q.correctIndex { return .correct }
        if idx == game.chosenIndex { return .wrong }
        return .dimmed
    }

    // MARK: Reveal / learn

    private func reveal(for q: Question) -> some View {
        let correct = game.lastAnswer?.isCorrect ?? false
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: correct ? "checkmark.seal.fill" : "lightbulb.fill")
                    .foregroundStyle(correct ? Tidbits.Palette.mint : Tidbits.Palette.coral)
                Text(correct ? "Nice — you knew it." : "Now you know.")
                    .font(Tidbits.TypeRamp.l3)
                    .foregroundStyle(Tidbits.Palette.ink)
                Spacer()
                if game.mode == .stake {
                    Text(correct ? "+\(game.currentStake)" : "+0")
                        .scaledFont(15, weight: .black, design: .rounded)
                        .foregroundStyle(correct ? Pop.mint.on : Tidbits.Palette.ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(correct ? Tidbits.Palette.mint : Tidbits.Palette.surface))
                        .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                }
                if game.mode == .closestCall {
                    Text("+\(game.lastGuessPoints)")
                        .scaledFont(15, weight: .black, design: .rounded)
                        .foregroundStyle(game.lastGuessPoints > 0 ? Pop.mint.on : Tidbits.Palette.ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(game.lastGuessPoints > 0 ? Tidbits.Palette.mint : Tidbits.Palette.surface))
                        .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                }
                if game.mode == .ordering {
                    Text("+\(game.lastOrderPoints)")
                        .scaledFont(15, weight: .black, design: .rounded)
                        .foregroundStyle(game.lastOrderPoints > 0 ? Pop.mint.on : Tidbits.Palette.ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(game.lastOrderPoints > 0 ? Tidbits.Palette.mint : Tidbits.Palette.surface))
                        .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                }
                if game.mode == .matching {
                    Text("+\(game.lastMatchPoints)")
                        .scaledFont(15, weight: .black, design: .rounded)
                        .foregroundStyle(game.lastMatchPoints > 0 ? Pop.mint.on : Tidbits.Palette.ink)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(game.lastMatchPoints > 0 ? Tidbits.Palette.mint : Tidbits.Palette.surface))
                        .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                }
            }
            if let spec = q.closest {
                let off = Int(abs(game.currentGuess - spec.answer).rounded())
                Text("You said \(closestFmt(game.currentGuess, spec)) · actual \(spec.formattedAnswer) · off by \(off)")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            if q.accepted != nil {
                Text("Answer: \(q.correctAnswer)")
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
            }
            if let spec = q.enumerate {
                let named = Set(game.enumNamed)
                Text("You named \(game.enumFilled.count) of \(spec.total)")
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: min(nameChipFloor, 300)), spacing: 6)], alignment: .leading, spacing: 6) {
                    ForEach(spec.displayNames, id: \.self) { name in
                        let got = named.contains(name)
                        Text(name)
                            .font(Tidbits.TypeRamp.l5).lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6).padding(.horizontal, 5)
                            .background(RoundedRectangle(cornerRadius: 8).fill(got ? Tidbits.Palette.mint.opacity(0.22) : Tidbits.Palette.surface))
                            .foregroundStyle(got ? Tidbits.Palette.ink : Tidbits.Palette.inkSoft)
                    }
                }
            }
            if !q.explanation.isEmpty {
                Text(q.explanation)
                    .font(Tidbits.TypeRamp.l4)
                    .foregroundStyle(Tidbits.Palette.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if game.mode == .barTrivia, let next = game.nextRoundAfterCurrent {
                Label("Round \(game.currentRoundNumber) complete · up next: \(next.title)", systemImage: "flag.checkered")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(game.mode.accent)
            }
            if let url = q.sourceLink {
                Link(destination: url) {
                    Label("Read \(q.sourceTitle) on Wikipedia", systemImage: "arrow.up.right.square")
                        .font(Tidbits.TypeRamp.l5)
                        .foregroundStyle(Tidbits.Palette.blueText)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private var nextBar: some View {
        Button(action: { game.advance() }) {
            Text(isLast ? "See Results"
                 : (game.nextRoundAfterCurrent.map { "Start \($0.title)" } ?? "Next"))
        }
        .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.ink, textColor: Tidbits.Palette.onInk, slab: Tidbits.Palette.inkSlab))
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    private var isLast: Bool {
        game.mode != .timeAttack && game.mode != .survival && game.index + 1 >= game.questions.count
    }

    // MARK: Networked night (host controls + held reveal)

    /// Shown after this device locks an answer, before the host reveals — so no
    /// one sees the answer early. The host's copy nudges them to reveal.
    private var lockedBeat: some View {
        let host = live?.role == .host
        return HStack(spacing: 10) {
            Image(systemName: "lock.fill").foregroundStyle(game.mode.accent)
            Text(host ? "Answer locked — reveal when everyone's in."
                      : "Locked in — waiting for the host to reveal…")
                .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .chunkyCard(fill: Tidbits.Palette.bgDeep)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    /// The host's pacing bar — "k of n answered" then a single button that reveals,
    /// then advances (the two beats the host picked).
    private func hostControlBar(_ live: LiveNight) -> some View {
        let revealed = game.phase == .reveal && !game.awaitingReveal
        return VStack(spacing: 8) {
            if !revealed {
                Text("\(live.answeredCount) of \(live.playerCount) answered")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            Button {
                if revealed { live.next() } else { live.reveal() }
            } label: {
                Text(revealed ? (isLast ? "See Results" : (game.nextRoundAfterCurrent.map { "Start \($0.title)" } ?? "Next Question"))
                              : "Reveal")
            }
            .buttonStyle(ChunkyButtonStyle(fill: revealed ? Tidbits.Palette.ink : game.mode.accent,
                                           textColor: revealed ? Tidbits.Palette.onInk : game.mode.pop.on))
        }
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }
}

// MARK: - Shared networked-night chrome (iOS)

/// The slim strip atop a networked night: the room code (host) or "you're in"
/// (joiner), and a live answered-count while a question is open.
struct NightRoomStrip: View {
    let live: LiveNight
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: live.role == .host ? "dot.radiowaves.left.and.right" : "iphone.radiowaves.left.and.right")
                .scaledFont(15, weight: .bold).foregroundStyle(Tidbits.Palette.coral)
            if live.role == .host {
                Text("ROOM \(live.roomCode)").scaledFont(16, weight: .black, design: .rounded)
                    .foregroundStyle(Tidbits.Palette.ink).kerning(1)
            } else {
                Text(live.roomName.isEmpty ? "Connected" : live.roomName)
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
            }
            Spacer()
            Label("\(live.playerCount)", systemImage: "person.2.fill")
                .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .pagePadding().padding(.top, 8).padding(.bottom, 2)
    }
}

/// The standings shown at each reveal — your row highlighted, the leader crowned.
struct NightStandingsCard: View {
    let live: LiveNight
    var body: some View {
        let sorted = live.players.sorted { $0.score > $1.score }
        return VStack(alignment: .leading, spacing: 8) {
            Text("STANDINGS").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            ForEach(sorted) { p in
                HStack(spacing: 8) {
                    if live.leaderSeat == p.seat {
                        Image(systemName: "crown.fill").scaledFont(13).foregroundStyle(Tidbits.Palette.yellow)
                    }
                    Text(p.name).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    if p.isHost { Text("HOST").scaledFont(10, weight: .black).foregroundStyle(Tidbits.Palette.inkSoft) }
                    Spacer()
                    Text("\(p.score)").scaledFont(17, weight: .black, design: .rounded, monospacedDigit: true)
                        .foregroundStyle(Tidbits.Palette.ink)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .chunkyCard(fill: p.seat == live.mySeat ? Tidbits.Palette.mint.opacity(0.22) : Tidbits.Palette.surface)
                .padding(.trailing, Tidbits.Metric.shadowOffset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
}

/// One confidence-chip button in Stake mode. Shows the tier label, its point
/// value, and how many remain; disabled at zero (unless already selected).
private struct StakeChip: View {
    let tier: StakeTier
    let selected: Bool
    let action: () -> Void

    var body: some View {
        let usable = tier.remaining > 0 || selected
        Button(action: action) {
            VStack(spacing: 2) {
                Text(tier.label).scaledFont(15, weight: .black, design: .rounded)
                Text("+\(tier.value) · \(tier.remaining) left").scaledFont(11, weight: .bold, design: .rounded)
            }
            .foregroundStyle(selected ? Pop.mint.on : Tidbits.Palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? Tidbits.Palette.mint : Tidbits.Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
            .opacity(usable ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!usable)
    }
}
#endif
