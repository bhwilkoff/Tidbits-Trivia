#if os(iOS)
import SwiftUI
import SwiftData

/// Home (rule R-HOME-1): ONE primary action — Quick Play — with everything else
/// visually secondary and the mode/category pickers behind a Customize sheet.
/// See docs/HOME-REDESIGN-PROPOSAL.md.
struct HomeView: View {
    @Environment(AppStore.self) private var store
    @Environment(GameCenterManager.self) private var gameCenter
    @Environment(EntitlementStore.self) private var entitlement
    @State private var launch: LaunchRequest?
    // TIDBITS_MARATHON_GAMES: how many rendered games are left to play, and where
    // in the mode x category grid we are. Verification only; nil in production.
    @State private var marathonRemaining: Int? = DebugHooks.marathonGames
    @State private var marathonIndex = 0
    @State private var showClubPaywall = false
    @State private var showClubHub = false
    @State private var showCustomize = false
    @State private var showNightSheet = false
    @State private var showNightSetup = false
    @State private var showParty = false
    @State private var showSettings = false
    @State private var showDailyArchive = false
    @State private var showMultiplayer = false
    @State private var showLiveJoin = false
    @State private var liveJoinCode = ""
    @State private var versusBot: BotProfile?
    @State private var showQuickMatch = false
    @Environment(\.modelContext) private var modelContext
    @State private var nightLaunch: NightLaunchRequest?
    @State private var hostLaunch: NightLaunchRequest?
    @AppStorage("tidbits.hasOnboarded") private var hasOnboarded = false
    // Marathon (Club — docs/CLUB-FEATURES-BUILD.md "Feature 3").
    @Query private var marathonRuns: [MarathonRun]
    @State private var showMarathonChoice = false
    // Link Wall (Club — docs/CLUB-FEATURES-BUILD.md "Feature 6"). Launched from the Club
    // hub (R-CLUB-1); Home still owns the cover so the board isn't stacked under a sheet.
    @State private var showLinkWall = false

    private var showOnboarding: Binding<Bool> {
        Binding(get: { !hasOnboarded || DebugHooks.forceOnboarding },
                set: { if !$0 { hasOnboarded = true } })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                // §13.4: two columns when the window has the room (the open iPhone Duo, an
                // iPad). The left column is the R-HOME-1 run down to Join; the right one the
                // daily habit and the other ways in. One column keeps the exact phone order.
                AdaptiveColumns(spacing: 18, alignment: .leading) {
                    QuickPlayHero(request: store.quickPlay,
                                  isFirstRun: !store.hasQuickPlayHistory,
                                  onPlay: { start(store.quickPlay) })
                    quickActionsRow
                    // R-JOIN-1 (iOS-DESIGN §5.1b): JOIN is the second thing on Home. A player
                    // in a room with a code on the wall must find it at a glance — it used to
                    // be a text link at the very bottom, and a row inside the Trivia Night sheet.
                    JoinGameCard { liveJoinCode = ""; showLiveJoin = true }
                    DailyCard(playedScore: DailyLog.todayScore) {
                        if DailyLog.playedToday { showDailyArchive = true }
                        else { start(LaunchRequest(mode: .daily, category: .named("mixed")), remember: false) }
                    }
                    .secondColumn()
                    TriviaNightCard { showNightSheet = true }
                        .secondColumn()
                    moreWaysSection
                        .secondColumn()
                    // R-CLUB-1 (iOS-DESIGN §5.2a): ONE Club door for the whole app. Members go
                    // to the hub; everyone else to the paywall. No other surface may offer Club.
                    ClubDoorCard(isClub: entitlement.isClub) { openClub() }
                        .secondColumn()
                }
            }
            .pagePadding()
            .readableColumn(ReadableWidth.twoColumns)          // §2.2a, §13.4
            .padding(.bottom, 32)
        }
        .background(Tidbits.Palette.bg.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // §13.8: a titled item, so it can move into the iPhone Duo's side strip.
                Button("Settings", systemImage: "gearshape.fill") { showSettings = true }
                    .tint(Tidbits.Palette.ink)
            }
        }
        .fullScreenCover(item: $launch) { req in
            GameContainerView(mode: req.mode, category: req.category, dailyDay: req.dailyDay, mixModes: req.mixModes)
        }
        // A rendered marathon: when one game's cover closes, open the next
        // combination straight away, so a thousand games play through the real
        // views in one session instead of a thousand app launches.
        .onChange(of: launch == nil) { _, closed in
            guard closed, let left = marathonRemaining, left > 0 else { return }
            marathonRemaining = left - 1
            let next = DebugHooks.marathonCombination(at: marathonIndex)
            marathonIndex += 1
            print("MARATHON-GAME\t\(marathonIndex)\t\(next.mode.rawValue)\t\(next.category.id)")
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(400))
                start(LaunchRequest(mode: next.mode, category: next.category), remember: false)
            }
        }
        .sheet(isPresented: $showDailyArchive) {
            DailyArchiveSheet { day in
                showDailyArchive = false
                start(LaunchRequest(mode: .daily, category: .named("mixed"), dailyDay: day), remember: false)
            }
        }
        .fullScreenCover(item: $nightLaunch) { req in
            NightContainerView(plan: req.plan, category: req.category)
        }
        .fullScreenCover(item: $hostLaunch) { req in
            NightHostView(plan: req.plan, category: req.category)
        }
        .fullScreenCover(isPresented: $showParty) { PartyContainerView() }
        .sheet(isPresented: $showCustomize) {
            CustomizeSheet(initial: DebugHooks.customizePick
                             .map { LaunchRequest(mode: $0.mode, category: $0.category) }
                             ?? store.quickPlay,
                           presets: store.presets,
                           onStart: { req in showCustomize = false; start(req) },
                           onSave: { store.savePreset($0) },
                           onDelete: { store.deletePreset($0) })
        }
        .sheet(isPresented: $showNightSheet) {
            NightEntrySheet(onStart: { showNightSheet = false; showNightSetup = true },
                            onJoin: { showNightSheet = false; liveJoinCode = ""; showLiveJoin = true })
        }
        .sheet(isPresented: $showNightSetup) {
            NightSetupView { plan, category, mode in
                switch mode {
                case .solo: nightLaunch = NightLaunchRequest(plan: plan, category: category)
                case .host: hostLaunch = NightLaunchRequest(plan: plan, category: category)
                }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showMultiplayer) {
            MultiplayerSheet(recentAccuracy: recentAccuracy,
                             onPickBot: { bot in showMultiplayer = false; versusBot = bot },
                             onQuickMatch: { showMultiplayer = false; showQuickMatch = true })
        }
        .fullScreenCover(isPresented: $showQuickMatch) {
            QuickMatchContainer()
        }
        .fullScreenCover(item: $versusBot) { bot in
            VersusContainerView(bot: bot)
        }
        // fullScreenCover, NOT a sheet. Being in a live game is a MODE, not a
        // detail you peek at: on iPad a sheet is a card floating over the Home
        // screen, so the player answered questions with the tab bar, the
        // wordmark and "Quick Play" still visible behind them — the game read as
        // a distraction from the app rather than the thing they were doing.
        // Every other gameplay surface here is already a fullScreenCover (solo,
        // Trivia Night, host, Party, Quick Match, Versus); Tidbits Live was the
        // only one presented as a sheet. It has its own Cancel / xmark / Done,
        // so it never depended on swipe-to-dismiss.
        .fullScreenCover(isPresented: $showLiveJoin) { LiveJoinView(initialCode: liveJoinCode) }
        .sheet(isPresented: $showClubPaywall) { ClubPaywallView() }
        .sheet(isPresented: $showClubHub) {
            ClubHubView(onStartWeakSpot: { showClubHub = false; openWeakSpot() },
                        onStartMarathon: { showClubHub = false; openMarathon() },
                        onOpenLinkWall: { showClubHub = false; openLinkWall() })
        }
        .fullScreenCover(isPresented: $showLinkWall) {
            LinkWallView(day: QuestionProvider.dayKey()) { showLinkWall = false }
        }
        // An alert, not a confirmation dialog: the button that asked lives in the Club hub,
        // which has closed by now, and at regular width a dialog is a popover that must
        // point at the control that asked (§13.9).
        .alert("Marathon in progress", isPresented: $showMarathonChoice) {
            Button("Resume") { start(LaunchRequest(mode: .marathon, category: .named("mixed")), remember: false) }
            Button("Start Over", role: .destructive) {
                Marathon.startNew(in: modelContext)
                start(LaunchRequest(mode: .marathon, category: .named("mixed")), remember: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let run = marathonRuns.first {
                Text("Question \(run.currentIndex + 1) of \(run.total) — resume where you left off, or start a fresh run.")
            }
        }
        .fullScreenCover(isPresented: showOnboarding) {
            OnboardingView { hasOnboarded = true }
        }
        // A round an external entry point asked for (Siri "surprise me", tidbits://daily).
        // Consumed here, on the surface that owns starting games — the router only ever
        // sets it. Cleared on read, or it would replay every time Play comes back.
        // Keyed on the id STRING: LaunchRequest can't be Equatable (TriviaCategory's
        // conformance is MainActor-isolated and this type is nonisolated), and the id is
        // already the stable identity SwiftUI uses for it elsewhere.
        // A scanned QR / tapped `…/live/CODE` link: open the join screen with the code
        // filled in. Checked on appear too, because a cold launch can drain the inbox
        // before this view's onChange is installed.
        .onChange(of: store.pendingLiveJoinCode) { _, _ in consumePendingJoin() }
        .onAppear { consumePendingJoin() }
        .onChange(of: store.pendingLaunch?.id) { _, _ in
            if let req = store.pendingLaunch { store.pendingLaunch = nil; start(req, remember: false) }
        }
        .task {
            if let req = store.pendingLaunch { store.pendingLaunch = nil; start(req, remember: false) }
            if launch == nil, let ap = DebugHooks.autoplay {
                start(LaunchRequest(mode: ap.mode, category: ap.category, mixModes: DebugHooks.mixModes))
            }
            if DebugHooks.openSettings || DebugHooks.openProfile { showSettings = true }
            if DebugHooks.openParty { showParty = true }
            if DebugHooks.openNightSetup { showNightSetup = true }
            if DebugHooks.openNightHost { hostLaunch = NightLaunchRequest(plan: .quick, category: .named("mixed")) }
            if DebugHooks.openCustomize { showCustomize = true }
            if let left = DebugHooks.marathonGames, left > 0, launch == nil {
                let first = DebugHooks.marathonCombination(at: 0)
                marathonIndex = 1
                marathonRemaining = left - 1
                print("MARATHON-GAME\t1\t\(first.mode.rawValue)\t\(first.category.id)")
                start(LaunchRequest(mode: first.mode, category: first.category), remember: false)
            }
            if DebugHooks.openMultiplayer { showMultiplayer = true }
            if let vb = DebugHooks.versusBot {
                versusBot = vb == "house" ? .house(playerAccuracy: recentAccuracy)
                    : BotProfile.presets.first { $0.id == vb } ?? .regular
            }
            if DebugHooks.openDailyArchive { showDailyArchive = true }
            if let jc = ProcessInfo.processInfo.environment["TIDBITS_LIVE_JOIN"], !jc.isEmpty {
                liveJoinCode = jc; showLiveJoin = true
            }
            if DebugHooks.openMarathon {
                start(LaunchRequest(mode: .marathon, category: .named("mixed")), remember: false)
            }
            // R-CLUB-1: every Club surface is reached through the hub, so the per-feature
            // hooks open the hub and let it route (it carries the same flags).
            if DebugHooks.openExpedition || DebugHooks.expeditionMapPreview != nil
                || DebugHooks.expeditionAutoplay != nil
                || DebugHooks.openStoryArchive || DebugHooks.openAtlas || DebugHooks.openClubHub {
                openClub()
            }
            if DebugHooks.openLinkWall { openLinkWall() }
        }
        .onChange(of: gameCenter.pendingChallengeMode) { _, m in
            if m != nil, let mode = gameCenter.consumePendingChallenge() {
                start(LaunchRequest(mode: mode, category: .named("mixed")))
            }
        }
    }

    /// Rolling accuracy over recent games — tunes the adaptive House bot.
    private var recentAccuracy: Double {
        var d = FetchDescriptor<GameRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 20
        let recs = (try? modelContext.fetch(d)) ?? []
        let total = recs.reduce(0) { $0 + $1.total }
        guard total > 0 else { return 0.6 }
        return Double(recs.reduce(0) { $0 + $1.correct }) / Double(total)
    }

    /// Launch a game and (unless it's the Daily) remember it as the Quick Play default.
    private func start(_ req: LaunchRequest, remember: Bool = true) {
        if remember { store.rememberSelection(mode: req.mode, category: req.category, mixModes: req.mixModes) }
        launch = req
    }

    /// R-CLUB-1 (iOS-DESIGN §5.2a): the app's ONE Club entry point. Members get the hub —
    /// six features, no locks, no upsell. Everyone else gets the paywall, which is now the
    /// only surface in the app allowed to make an offer.
    private func openClub() {
        if entitlement.isClub { showClubHub = true } else { showClubPaywall = true }
    }

    /// Club members launch the arena directly; everyone else sees the existing
    /// paywall (never a blank wall — CLAUDE.md "gating + verification convention").
    private func openWeakSpot() {
        if entitlement.isClub {
            start(LaunchRequest(mode: .weakSpot, category: .named("mixed")), remember: false)
        } else {
            showClubPaywall = true
        }
    }

    /// Club members launch (or resume) today's board directly; everyone else
    /// sees the existing paywall — never a blank wall.
    private func openLinkWall() {
        if entitlement.isClub { showLinkWall = true } else { showClubPaywall = true }
    }

    /// Members with a run in progress get the Resume/Start Over choice; with
    /// no run, they launch straight into a fresh one. Non-members see the
    /// existing paywall — never a blank wall.
    private func openMarathon() {
        guard entitlement.isClub else { showClubPaywall = true; return }
        if marathonRuns.first != nil {
            showMarathonChoice = true
        } else {
            start(LaunchRequest(mode: .marathon, category: .named("mixed")), remember: false)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            // The wordmark is one word: at the largest sizes it shrinks to the line
            // rather than truncating (it is a logo, not prose).
            Text("TIDBITS")
                .scaledFont(44, weight: .black, design: .rounded)
                .foregroundStyle(Tidbits.Palette.ink)
                .kerning(1)
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text("Trivia from the whole of Wikipedia.")
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    /// R-HOME-1a: the hero is ONE action — Surprise + Customize live here,
    /// two quiet equal-weight secondary buttons directly beneath it.
    private func consumePendingJoin() {
        guard let code = store.pendingLiveJoinCode, !code.isEmpty else { return }
        store.pendingLiveJoinCode = nil
        liveJoinCode = code
        showLiveJoin = true
    }

    private var quickActionsRow: some View {
        ReflowStack(spacing: 14, columnAt: .xxxLarge) {
            QuickActionButton(symbol: "die.face.5.fill", title: "Surprise me") { start(store.surpriseMe()) }
            QuickActionButton(symbol: "slider.horizontal.3", title: "Customize") { showCustomize = true }
        }
    }

    private var moreWaysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("More ways to play")
                .font(Tidbits.TypeRamp.l2)
                .foregroundStyle(Tidbits.Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ReflowStack(spacing: 14) {
                SmallTile(symbol: "person.2.fill", title: "Pass & Play", fill: .grape) { showParty = true }
                // Live surface now (Decision 038): v0 Play-vs-CPU inside;
                // the Quick Match row is the honest v1 slot.
                SmallTile(symbol: "globe.americas.fill", title: "Online Multiplayer", fill: .blue) { showMultiplayer = true }
            }
        }
    }
}

// MARK: - Quick Play hero (the ONE primary action)

private struct QuickPlayHero: View {
    let request: LaunchRequest
    let isFirstRun: Bool
    let onPlay: () -> Void

    private var fg: Color { Pop.coral.on }

    // ONE action, one real Button (R-HOME-1a) — no embedded second target.
    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: "play.fill").scaledFont(28, weight: .black).glyphGrowthCap()
                    Text("QUICK PLAY")
                        .scaledFont(30, weight: .black, design: .rounded).kerning(0.5)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Pop.coral.onTitle)   // D4: the hero title stays white on coral in light
                Text("\(request.mode.title.uppercased()) · \(request.category.name.uppercased())")
                    .font(Tidbits.TypeRamp.l6)
                    .foregroundStyle(fg.opacity(0.95))
                Text(isFirstRun ? "Tap to play — customize anytime" : "Jump straight into a round")
                    .font(Tidbits.TypeRamp.l5)
                    .foregroundStyle(fg.opacity(0.85))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .chunkyCard(fill: Tidbits.Palette.coral)
        }
        .buttonStyle(.plain)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }
}

/// One of the two quiet secondary actions under the hero (R-HOME-1a).
private struct QuickActionButton: View {
    let symbol: String
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).scaledFont(17, weight: .bold)
                Text(title).font(Tidbits.TypeRamp.l3)
            }
            .foregroundStyle(Tidbits.Palette.ink)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(Tidbits.Palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Small tile (More ways to play)

private struct SmallTile: View {
    let symbol: String
    let title: String
    let fill: Pop
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).scaledFont(24, weight: .black).glyphGrowthCap()
                Text(title).font(Tidbits.TypeRamp.l3)
            }
            .foregroundStyle(fill.on)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .padding(14)
            .chunkyCard(fill: fill.fill)
        }
        .buttonStyle(.plain)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }
}

// MARK: - Unified Trivia Night sheet (host OR join — backlog #4)

private struct NightEntrySheet: View {
    let onStart: () -> Void
    let onJoin: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Trivia Night")
                .scaledFont(30, weight: .black, design: .rounded)
                .foregroundStyle(Tidbits.Palette.ink)
            Text("A night of mixed rounds — every kind of question. Host for the room, or join someone's code. Apple or Android, same code.")
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
            Button(action: onStart) {
                nightRow(symbol: "play.fill", title: "Start a night", sub: "Host for others, or play solo", on: .coral)
                    .chunkyCard(fill: Tidbits.Palette.coral)
            }
            .buttonStyle(.plain)
            Button(action: onJoin) {
                nightRow(symbol: "number", title: "Join a night", sub: "Enter a host's 4-letter code", on: .teal)
                    .chunkyCard(fill: Tidbits.Palette.teal)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(Tidbits.Palette.bg)   // §9.7: paper, not glass over Home's cards
    }

    private func nightRow(symbol: String, title: String, sub: String, on: Pop) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).scaledFont(24, weight: .black).glyphGrowthCap()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Tidbits.TypeRamp.l3)
                Text(sub).font(Tidbits.TypeRamp.l5).opacity(0.9)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").scaledFont(15, weight: .bold).glyphGrowthCap()
        }
        .foregroundStyle(on.on)
        .padding(16)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Customize sheet (mode + category + presets, one Start)

private struct CustomizeSheet: View {
    let initial: LaunchRequest
    let presets: [GamePreset]
    let onStart: (LaunchRequest) -> Void
    let onSave: (GamePreset) -> Void
    let onDelete: (GamePreset) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var modes: Set<GameMode>
    @State private var category: TriviaCategory
    @State private var showAllModes: Bool
    @State private var saving = false
    @State private var presetName = ""

    private let coreModes: [GameMode] = [.classic, .timeAttack, .survival, .stake]
    private var playableModes: [GameMode] {
        // .weakSpot / .marathon are Club-only and never a free Customize pick —
        // each has its own Home entry point (docs/CLUB-FEATURES-BUILD.md).
        GameMode.allCases.filter { $0 != .daily && $0 != .barTrivia && $0 != .mix && $0 != .weakSpot && $0 != .marathon }
    }
    // 150pt floor: every mode/category name fits ONE line — narrower cells
    // mid-word-wrapped "Survival"/"Geography" (the owner's "text is bad" bug).
    // §14.4: the floor grows with the text so a name still fits its chip; at the
    // accessibility sizes the grid is one column and a long name may wrap.
    @ScaledMetric(relativeTo: .headline) private var chipFloor: CGFloat = 150
    @Environment(\.dynamicTypeSize) private var typeSize
    private var grid: [GridItem] { [GridItem(.adaptive(minimum: min(chipFloor, 300)), spacing: 10)] }
    private var chipLines: Int? { typeSize.isAccessibilitySize ? nil : 1 }

    init(initial: LaunchRequest, presets: [GamePreset],
         onStart: @escaping (LaunchRequest) -> Void,
         onSave: @escaping (GamePreset) -> Void,
         onDelete: @escaping (GamePreset) -> Void) {
        self.initial = initial; self.presets = presets
        self.onStart = onStart; self.onSave = onSave; self.onDelete = onDelete
        let initialModes: Set<GameMode> = initial.mode == .mix
            ? Set(initial.mixModes ?? [.classic]) : [initial.mode]
        _modes = State(initialValue: initialModes)
        _category = State(initialValue: initial.category)
        _showAllModes = State(initialValue: !initialModes.isSubset(of: [GameMode.classic, .timeAttack, .survival, .stake]))
    }

    /// The launch this sheet currently describes: one mode plays it straight;
    /// several become a Custom Mix drawn across all of them.
    private var request: LaunchRequest {
        if modes.count == 1, let only = modes.first {
            return LaunchRequest(mode: only, category: category)
        }
        let ordered = playableModes.filter { modes.contains($0) }
        return LaunchRequest(mode: .mix, category: category, mixModes: ordered)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    modeSection
                    categorySection.id("category")
                    if !presets.isEmpty { presetsSection }
                }
                .padding(20)
            }
            // With every mode shown, the category grid sits well below the fold, and
            // this dev box has no GUI simulator to scroll — so a run that asked for a
            // specific combination scrolls to the thing it asked about.
            .task {
                guard DebugHooks.customizePick != nil else { return }
                try? await Task.sleep(for: .milliseconds(300))
                proxy.scrollTo("category", anchor: .top)
            }
            .background(Tidbits.Palette.bg.ignoresSafeArea())
            .navigationTitle("Customize a game")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save preset") { presetName = suggestedName; saving = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { onStart(request) } label: {
                    Label(modes.count > 1 ? "Start the Mix (\(modes.count) modes)" : "Start",
                          systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Pop.coral.on))
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
            .alert("Save this combination", isPresented: $saving) {
                TextField("Name", text: $presetName)
                Button("Save") {
                    let name = presetName.trimmingCharacters(in: .whitespaces)
                    let m = modes.count == 1 ? (modes.first ?? .classic) : .mix
                    if !name.isEmpty {
                        onSave(GamePreset(name: name, mode: m, categoryIDs: [category.id],
                                          modeIDs: playableModes.filter { modes.contains($0) }.map(\.rawValue)))
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        }
        .presentationDetents([.large])
    }

    private var suggestedName: String {
        modes.count == 1 ? "\(category.name) \(modes.first?.title ?? "")"
                         : "\(category.name) Mix"
    }

    private var modeBlurb: String {
        if modes.count == 1, let m = modes.first { return "\(m.title): \(m.blurb)" }
        return "Custom Mix: questions drawn from all \(modes.count) selected modes, shuffled together."
    }

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mode").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            LazyVGrid(columns: grid, alignment: .leading, spacing: 10) {
                ForEach(showAllModes ? playableModes : coreModes) { m in
                    // Multi-select: tap toggles; the last selected can't be removed.
                    ModeChip(mode: m, selected: modes.contains(m)) {
                        if modes.contains(m) { if modes.count > 1 { modes.remove(m) } }
                        else { modes.insert(m) }
                    }
                }
            }
            // Bare mode names ("Stake", "Which First?") don't explain
            // themselves — one mode shows its blurb; several explain the mix.
            Text(modeBlurb)
                .font(Tidbits.TypeRamp.l5)
                .foregroundStyle(Tidbits.Palette.inkSoft)
            Button { withAnimation { showAllModes.toggle() } } label: {
                Text(showAllModes ? "Show fewer modes" : "Show all modes")
                    .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.blueText)
            }
        }
    }

    /// The mode whose coverage the category grid reflects. A Custom Mix spans
    /// several, so it is only honest to dim a category none of them can fill.
    private var coverageModes: [GameMode] { modes.isEmpty ? [.classic] : Array(modes) }

    private func canFill(_ c: TriviaCategory) -> Bool {
        coverageModes.contains { QuestionProvider.canFill(mode: $0, categoryID: c.id) }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Category").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            LazyVGrid(columns: grid, alignment: .leading, spacing: 10) {
                ForEach(TriviaCategory.all) { c in
                    let on = category.id == c.id
                    let thin = !canFill(c)
                    Button { category = c } label: {
                        Text(c.name)
                            .font(Tidbits.TypeRamp.l3)
                            .lineLimit(chipLines).minimumScaleFactor(0.8)
                            .foregroundStyle(on ? c.pop.on : Tidbits.Palette.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 12).padding(.vertical, 11)
                            .background(Capsule().fill(on ? c.color : Tidbits.Palette.surface))
                            .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                            // Dimmed, not disabled: the round still plays, it just
                            // won't be the category you asked for. Taking the choice
                            // away would be a worse answer than telling the truth.
                            .opacity(thin && !on ? 0.45 : 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if !canFill(category) {
                Text("\(category.name) has no \(coverageModes.count == 1 ? coverageModes[0].title : "questions") "
                     + "for this mode yet — you'll get a mixed round.")
                    .font(Tidbits.TypeRamp.l5)
                    .foregroundStyle(Tidbits.Palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("My presets").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            LazyVGrid(columns: grid, alignment: .leading, spacing: 10) {
                ForEach(presets) { p in
                    Button {
                        if p.mode == .mix, let ids = p.modeIDs {
                            modes = Set(ids.compactMap(GameMode.init(rawValue:)))
                            if modes.isEmpty { modes = [.classic] }
                            showAllModes = true
                        } else { modes = [p.mode] }
                        category = .named(p.primaryCategoryID)
                    } label: {
                        Text(p.name)
                            .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                            .lineLimit(chipLines).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 12).padding(.vertical, 11)
                            .background(Capsule().fill(Tidbits.Palette.surface))
                            .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) { onDelete(p) } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        }
    }
}

// MARK: - Daily card (kept prominent — the daily-return habit)

private struct DailyCard: View {
    /// Non-nil once today's Daily is done — the card flips to its locked
    /// state and the tap opens the Previous Tidbits archive (R-DAILY-1).
    let playedScore: Int?
    let action: () -> Void
    @Environment(PlayerIdentityStore.self) private var identity
    private var dayStreak: Int { identity.profile?.streak.current ?? 0 }
    @AppStorage(DailyRun.key) private var dailyRuns = Data()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: playedScore == nil ? "sun.max.fill" : "checkmark.seal.fill")
                    .scaledFont(34, weight: .black).glyphGrowthCap()
                    .foregroundStyle(Tidbits.Palette.ink)
                VStack(alignment: .leading, spacing: 3) {
                    Text("DAILY TIDBIT")
                        .font(Tidbits.TypeRamp.l2)
                        .foregroundStyle(Tidbits.Palette.ink)
                    if let playedScore {
                        Text("Done for today — you scored \(playedScore).\(dayStreak >= 2 ? " 🔥 \(dayStreak)-day streak kept alive." : "") New set tomorrow.")
                            .font(Tidbits.TypeRamp.l5)
                            .foregroundStyle(Tidbits.Palette.ink.opacity(0.75))
                            .multilineTextAlignment(.leading)
                        Text("Play previous days")
                            .font(Tidbits.TypeRamp.l5)
                            .foregroundStyle(Tidbits.Palette.ink)
                            .underline()
                    } else if let resume = DailyRun.continueLabel(dailyRuns, day: QuestionProvider.dayKey()) {
                        Text(resume)
                            .font(Tidbits.TypeRamp.l5)
                            .foregroundStyle(Tidbits.Palette.ink)
                    } else {
                        Text(dayStreak >= 2 ? "🔥 \(dayStreak)-day streak — play today's 7 to keep it going" : "7 questions. Everyone gets the same set. Start your streak.")
                            .font(Tidbits.TypeRamp.l5)
                            .foregroundStyle(Tidbits.Palette.ink.opacity(0.75))
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right.circle.fill")
                    .scaledFont(26, weight: .bold).glyphGrowthCap()
                    .foregroundStyle(Tidbits.Palette.ink)
            }
            .padding(18)
            .chunkyCard(fill: Tidbits.Palette.yellow)
        }
        .buttonStyle(.plain)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }
}

// MARK: - Previous Tidbits (the Daily archive, R-DAILY-1)

private struct DailyArchiveSheet: View {
    let onPlay: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    ForEach(DailyLog.recentDays(), id: \.day) { entry in
                        row(for: entry)
                    }
                } footer: {
                    Text("Every day has its own set of 7 — the same for everyone. Catching up on a missed day doesn't change your streak.")
                }
                }
                .listRowBackground(Tidbits.Palette.groupedRow)
            }
            .tidbitsGroupedBackground()
            .navigationTitle("Previous Tidbits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func row(for entry: (day: String, score: Int?)) -> some View {
        let today = QuestionProvider.dayKey()
        HStack {
            Text(DailyLog.label(for: entry.day, today: today))
            Spacer()
            if let score = entry.score {
                Text("Scored \(score)")
                    .font(Tidbits.TypeRamp.l5)
                    .foregroundStyle(Tidbits.Palette.inkSoft)
            } else if entry.day == today {
                Button("Play") { onPlay(entry.day) }.buttonStyle(.borderedProminent).tint(Tidbits.Palette.coral)
            } else {
                Button("Play") { onPlay(entry.day) }.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Trivia Night card (one unified entry → the host/join sheet)

private struct TriviaNightCard: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "party.popper.fill")
                    .scaledFont(30, weight: .black).glyphGrowthCap()
                    .foregroundStyle(Pop.coral.onTitle)
                VStack(alignment: .leading, spacing: 3) {
                    Text("TRIVIA NIGHT")
                        .font(Tidbits.TypeRamp.l2)
                        .foregroundStyle(Pop.coral.onTitle)
                    Text("Host or join a night of mixed rounds.")
                        .font(Tidbits.TypeRamp.l5)
                        .foregroundStyle(Pop.coral.on.opacity(0.85))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right.circle.fill")
                    .scaledFont(26, weight: .bold).glyphGrowthCap()
                    .foregroundStyle(Pop.coral.onTitle)
            }
            .padding(18)
            .chunkyCard(fill: Tidbits.Palette.coral)
        }
        .buttonStyle(.plain)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }
}

// MARK: - Join a game (R-JOIN-1 — the second thing on Home)

/// The one door for a player with a code. Teal, so it is neither the coral hero
/// nor a Trivia Night card, and it says the two ways in: type the code, or scan.
private struct JoinGameCard: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "qrcode.viewfinder")
                    .scaledFont(30, weight: .black).glyphGrowthCap()
                VStack(alignment: .leading, spacing: 3) {
                    Text("JOIN A GAME")
                        .font(Tidbits.TypeRamp.l2)
                    Text("Enter the host's 4-letter code, or scan the QR on the big screen.")
                        .font(Tidbits.TypeRamp.l5).opacity(0.85)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right.circle.fill")
                    .scaledFont(26, weight: .bold).glyphGrowthCap()
            }
            .foregroundStyle(Pop.teal.on)
            .padding(18)
            .chunkyCard(fill: Tidbits.Palette.teal)
        }
        .buttonStyle(.plain)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
        .accessibilityLabel("Join a game")
    }
}

// MARK: - Weak-Spot Arena card (Club — docs/CLUB-FEATURES-BUILD.md "Feature 1")

/// R-CLUB-1 (iOS-DESIGN §5.2a): the app's ONE Club entry point. Deliberately QUIET —
/// a single row below the free surfaces, not a hero and not four locked cards. Members
/// see a member badge instead of a price, so the door stops selling once they're in.
private struct ClubDoorCard: View {
    let isClub: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: isClub ? "star.circle.fill" : "star.circle")
                    .scaledFont(24, weight: .bold).glyphGrowthCap()
                    .foregroundStyle(Tidbits.Palette.blue).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tidbits Club").font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    Text(isClub ? "Your six Club features, all in one place."
                                : "Six optional extras for getting better. Everything else in Tidbits is free.")
                        .font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                        .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").scaledFont(14, weight: .bold).glyphGrowthCap()
                    .foregroundStyle(Tidbits.Palette.inkSoft)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .chunkyCard(fill: Tidbits.Palette.surface)
        }
        .buttonStyle(.plain)
    }
}

private struct ModeChip: View {
    let mode: GameMode
    let selected: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: mode.symbol).scaledFont(15, weight: .bold)
                Text(mode.title).font(Tidbits.TypeRamp.l3)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(selected ? mode.pop.on : Tidbits.Palette.ink)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(Capsule().fill(selected ? mode.accent : Tidbits.Palette.surface))
            .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

#if SHOTS
// The screenshot copy's Gallery opens these; the views stay private to the app.
@MainActor func shotsNightEntry() -> some View { NightEntrySheet(onStart: {}, onJoin: {}) }
#endif

#endif
