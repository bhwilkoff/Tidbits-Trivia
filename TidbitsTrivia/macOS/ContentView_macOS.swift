#if os(macOS)
import SwiftUI
import SwiftData

// MARK: - Root View (macOS)
//
// The Mac shell (macOS-DESIGN Part B): a NavigationSplitView (sidebar Section
// enum → one detail column), NOT the iOS per-tab stack. A game in progress
// REPLACES the window root (Rule 4 / §B2) — never an overlay on the split view,
// whose toolbar + sidebar toggle would bleed through.

struct ContentView_macOS: View {
    @Environment(AppStore.self) private var store
    @Environment(\.modelContext) private var modelContext
    @State private var section: SidebarSection? = .play
    /// TIDBITS_PAYWALL=1 — mirrors the tvOS hook. The Mac is the only surface here that
    /// can answer "does the REAL App Store return our plans": StoreKit's sandbox needs
    /// actual hardware, so a simulator can only ever exercise the local .storekit file.
    /// Launched outside Xcode, this opens the paywall on the same path App Review takes
    /// and `loadProducts()` prints what App Store Connect actually returned.
    @State private var diagPaywall = false
    @State private var path = NavigationPath()
    /// The active game. When set, the game surface REPLACES the split view as
    /// the window root (macOS-DESIGN §B2).
    @State private var launch: LaunchRequest?
    /// An Expedition stage in play (docs/CLUB-FEATURES-BUILD.md "Feature 5")
    /// — also replaces the window root, carrying the campaign context
    /// `LaunchRequest` alone can't express.
    @State private var expeditionLaunch: ExpeditionStageLaunch_macOS?
    /// A live-generated (Create) game — also replaces the window root.
    @State private var customGame: CustomLaunch?
    /// A solo Trivia Night — also replaces the window root.
    @State private var nightLaunch: NightLaunchRequest?
    /// "Join a game" — the Mac's player-side surface (MacLiveJoinView_macOS).
    @State private var joinCode: String?
    /// A Play-vs-CPU match — also replaces the window root.
    @State private var versusBot: BotProfile?
    /// Local pass-and-play (2–4 at one Mac) — also replaces the window root.
    @State private var showParty = false
    /// A Tidbits Live event being previewed solo — replaces the window root.
    @State private var livePreview: LiveEvent?
    /// A Tidbits Live event being HOSTED (the emcee cockpit) — replaces the root.
    @State private var liveHost: LiveEvent?
    /// A2.13: the interrupted night this launch is picking back up, if the host said yes.
    @State private var liveResume: LiveNightSnapshot?
    @AppStorage("tidbits.hasOnboarded") private var hasOnboarded = false

    var body: some View {
        Group {
            if let launch {
                GameContainerView_macOS(request: launch) { self.launch = nil }
                    .transition(.opacity)
            } else if let customGame {
                CustomGameContainer_macOS(topic: customGame.topic, questions: customGame.questions) {
                    self.customGame = nil
                }
                .transition(.opacity)
            } else if let joinCode {
                // Root replacement, not a sheet: a player in someone's game owns the
                // window, the same rule the in-progress game follows (macOS-DESIGN).
                MacLiveJoinView_macOS(initialCode: joinCode) { self.joinCode = nil }
            } else if let nightLaunch {
                NightContainer_macOS(plan: nightLaunch.plan, category: nightLaunch.category) {
                    self.nightLaunch = nil
                }
                .transition(.opacity)
            } else if let versusBot {
                VersusContainer_macOS(bot: versusBot) { self.versusBot = nil }
                    .transition(.opacity)
            } else if showParty {
                PartyContainer_macOS { showParty = false }
                    .transition(.opacity)
            } else if let livePreview {
                LivePreviewContainer_macOS(event: livePreview) { self.livePreview = nil }
                    .transition(.opacity)
            } else if let liveHost {
                LiveHostContainer_macOS(event: liveHost, resume: liveResume) { self.liveHost = nil; self.liveResume = nil }
                    .transition(.opacity)
            } else if let expeditionLaunch {
                GameContainerView_macOS(request: LaunchRequest(mode: .classic, category: .named(expeditionLaunch.stage.categoryID)),
                                        onClose: { self.expeditionLaunch = nil },
                                        expedition: expeditionLaunch.expedition,
                                        expeditionStageIndex: expeditionLaunch.stageIndex)
                    .transition(.opacity)
            } else {
                shell
            }
        }
        .animation(.snappy(duration: 0.2), value: launch?.id)
        .animation(.snappy(duration: 0.2), value: customGame?.id)
        .animation(.snappy(duration: 0.2), value: nightLaunch?.id)
        .animation(.snappy(duration: 0.2), value: versusBot?.id)
        .animation(.snappy(duration: 0.2), value: showParty)
        .animation(.snappy(duration: 0.2), value: livePreview?.id)
        .animation(.snappy(duration: 0.2), value: liveHost?.id)
        .animation(.snappy(duration: 0.2), value: expeditionLaunch?.id)
        .sheet(isPresented: $diagPaywall) { ClubPaywallView_macOS() }
        .onChange(of: store.inbox) { _, _ in handleInbox() }
        .onAppear { handleInbox() }
        // "Play" on a Game Center challenge. Never interrupts a game or a hosted night.
        .onChange(of: GameCenterManager.shared.pendingChallengeMode) { _, _ in
            if launch == nil, customGame == nil, nightLaunch == nil, liveHost == nil,
               let mode = GameCenterManager.shared.consumePendingChallenge() {
                start(LaunchRequest(mode: mode, category: .named("mixed")))
            }
        }
        .task {
            DebugHooks.seedRecordsIfRequested(modelContext)
            // Screenshot/CI hook (parity with iOS/tvOS): TIDBITS_AUTOPLAY="mode:category".
            if launch == nil, let ap = DebugHooks.autoplay {
                start(LaunchRequest(mode: ap.mode, category: ap.category, mixModes: DebugHooks.mixModes))
            }
            if !showParty, DebugHooks.openParty { showParty = true }
            // TIDBITS_NIGHT_HOST=1 — host a NETWORKED night from launch.
            //
            // On the Mac that is the LIVE COCKPIT, not NightContainer. The Mac's
            // "Trivia Night" is a solo mode (`hostPaced: false`) that never opens a
            // room, so wiring this hook to it produced a Mac playing by itself while
            // a matrix run waited for a room that was never going to exist. The
            // cockpit is the Mac's networked-host idiom — it is the surface with the
            // join code, the QR, the standings and the projector.
            //
            // Trivia Night and Tidbits Live publish to the SAME live/{code} room, so a
            // joiner cannot tell which opened it. That is what makes the hook mean the
            // same thing on all six platforms: "host a night other devices can join."
            // TIDBITS_LIVE_JOIN — join a room by code. Every other platform honoured
            // this; the Mac had no join surface at all, so it was told to join in every
            // cross-platform run and landed on its Home screen.
            if joinCode == nil, let c = DebugHooks.openLiveJoin { joinCode = c }
            if liveHost == nil, DebugHooks.openNightHost {
                liveHost = await Self.quickNightEvent()
            }
            if versusBot == nil, let vb = DebugHooks.versusBot {
                versusBot = vb == "house" ? .house(playerAccuracy: 0.6) : (BotProfile.presets.first { $0.id == vb } ?? .regular)
            }
            if liveHost == nil, ProcessInfo.processInfo.environment["TIDBITS_LIVE_HOST"] == "1" {
                liveHost = await Self.quickNightEvent(name: "Friday Pub Quiz")
            }
            // TIDBITS_LIVE_HOST_FILE=<event file> hosts an IMPORTED night (a Kahoot
            // import, a co-host's export) instead of the generated quick night, so the
            // projector can be photographed showing a question that carries a picture.
            // The generated night never has one, and a surface nothing can drive is
            // untested (hooks-are-coverage). A bare filename resolves inside the
            // sandbox's Documents, exactly like TIDBITS_LIVE_FILE. No-op in production.
            if liveHost == nil, let p = ProcessInfo.processInfo.environment["TIDBITS_LIVE_HOST_FILE"], !p.isEmpty {
                let url = p.contains("/")
                    ? URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
                    : FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                        .appendingPathComponent(p)
                if LivePackage.isPackage(url), let data = try? Data(contentsOf: url) {
                    liveHost = try? LivePackage.importIntoStore(data).event   // a .tidbits package, media and all
                } else {
                    liveHost = try? LiveEventFile.read(from: url)
                }
            }
            // Resolve against the MAC's sections, not AppStore.Tab. That enum is the
            // iOS tab set (play/records/create), so every Mac-only section had to be
            // special-cased — "live" was, and "leaderboard" was not, which meant
            // TIDBITS_TAB=leaderboard silently opened Play and the QA scenario spent
            // its life grading the wrong screen while passing.
            if let raw = ProcessInfo.processInfo.environment["TIDBITS_TAB"],
               let mac = SidebarSection(rawValue: raw) {
                section = mac
            } else if let tab = DebugHooks.initialTab {
                section = SidebarSection(rawValue: tab.rawValue)
            }
            if DebugHooks.showPaywall { diagPaywall = true }
        }
    }

    private var shell: some View {
        NavigationSplitView {
            // Explicit .tag(item) so the row tag type matches the selection
            // binding (SidebarSection). Without it the List auto-tags rows by
            // their String id, the types mismatch, and clicks never select.
            List(selection: $section) {
                ForEach(SidebarSection.allCases) { item in
                    Label(item.title, systemImage: item.symbol)
                        .tag(item)
                }
            }
            // Discoverable entry to Settings + Sign in with Apple. ⌘, still works; this is the
            // visible affordance (the app menu alone wasn't discoverable). SettingsLink opens the
            // native Settings scene.
            .safeAreaInset(edge: .bottom) {
                SettingsLink {
                    Label("Settings & Account", systemImage: "gearshape.fill")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            detail
        }
        .tint(Tidbits.Palette.accent)
        // ⌘N (menu bar) → start Quick Play. focusedSceneValue is only live while
        // the shell is on screen, so ⌘N is naturally disabled mid-game.
        .focusedSceneValue(\.newGame, NewGameAction { start(store.quickPlay) })
        .focusedSceneValue(\.joinGame, JoinGameAction { joinCode = "" })
        .sheet(isPresented: Binding(get: { !hasOnboarded }, set: { if !$0 { hasOnboarded = true } })) {
            OnboardingSheet_macOS { hasOnboarded = true }
        }
        // sheet(item:) not isPresented: — the id and the presentation must arrive in the
        // same state change, or a second link races the first sheet's dismissal.
        .sheet(item: Binding(get: { store.pendingItemID.map(SharedItemID_macOS.init) },
                             set: { store.pendingItemID = $0?.id })) { item in
            SharedItemView_macOS(id: item.id)
        }
    }

    @ViewBuilder private var detail: some View {
        Group {
            // TIDBITS_LIVE_AVSELFTEST=1 — prove clip references actually work in THIS
            // build, on the glass. The failure it checks for is invisible from the
            // outside: the entitlement is a build-time fact, the old bookmark call
            // swallowed its error, and the only symptom was a Play button that did
            // nothing in a bar. No-op in production.
            if ProcessInfo.processInfo.environment["TIDBITS_LIVE_AVSELFTEST"] == "1" {
                Text(LiveClip.selfTestSummary())
                    .font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Tidbits.Palette.bg)
            } else {
            NavigationStack(path: $path) {
                switch section ?? .play {
                case .play:    HomeView_macOS(onPlay: start, onNight: { nightLaunch = $0 },
                                              onJoinNight: { joinCode = "" }, onVersus: { versusBot = $0 },
                                              onParty: { showParty = true },
                                              onExpedition: { expedition, stageIndex in
                                                  expeditionLaunch = ExpeditionStageLaunch_macOS(expedition: expedition, stageIndex: stageIndex)
                                              })
                case .records: RecordsView_macOS(onPlay: start)
                case .leaderboard: LeaderboardView_macOS(onHostANight: { section = .live })
                case .create:  CreateView_macOS { topic, qs in customGame = CustomLaunch(topic: topic, questions: qs) }
                case .live:    LiveBuilderView_macOS(onPreview: { livePreview = $0 },
                                                     onHost: { liveHost = $0 },
                                                     onResume: { snap in liveResume = snap; liveHost = snap.event })   // A2.13
                }
            }
            }
        }
        .tint(Tidbits.Palette.accent)
    }

    /// Launch a game and (unless it's the Daily) remember it as the Quick Play
    /// default — the same rule as the iOS Home (R-HOME-1).
    private func start(_ request: LaunchRequest) {
        if request.mode != .daily {
            store.rememberSelection(mode: request.mode, category: request.category, mixModes: request.mixModes)
        }
        launch = request
    }

    /// Deep links land in the store inbox (App.onOpenURL) and are consumed here
    /// once foregrounded — never mutating navigation from outside the view tree.
    private func handleInbox() {
        for link in store.drainInbox() {
            switch link {
            case .daily:
                section = .play
                launch = LaunchRequest(mode: .daily, category: .named("mixed"))
            case .topic, .category:
                section = .play
            case .quiz(let id):
                store.pendingSharedQuizID = id
                section = .create
            case .item(let id):
                // A single shared question belongs to no sidebar section — it is a thing
                // someone sent you, so it opens as a sheet over wherever you were.
                store.pendingItemID = id
            case .surprise:
                section = .play
                launch = store.surpriseMe()
            case .live(let code):
                // A `…/live/CODE` link on the Mac opens the join screen with the code.
                joinCode = code
            case .package(let url):
                // Double-clicked .tidbits: the Live builder imports it (§8.2).
                section = .live
                store.pendingPackageURL = url
            }
        }
    }

    /// The two-round event both host hooks open. Shared so TIDBITS_NIGHT_HOST and
    /// TIDBITS_LIVE_HOST cannot drift into hosting different things.
    static func quickNightEvent(name: String = "Quick Night") async -> LiveEvent {
        var ev = LiveEvent(name: name)
        // G5: TIDBITS_LIVE_BOARD=1 makes round 1 a pick-a-category BOARD round, so
        // the projector's grid is reachable at all. Without it `currentRoundBoard`
        // is nil, TIDBITS_LIVE_STATE=board renders the ordinary question slide, and
        // the scenario would photograph the wrong screen while passing
        // (hooks-are-coverage). No-op in production.
        if ProcessInfo.processInfo.environment["TIDBITS_LIVE_BOARD"] == "1" {
            ev.rounds.append(await LiveEventStore.buildBoardRound(
                categories: ["history", "science", "music", "screen", "geography"]))
        }
        // Wave B: TIDBITS_LIVE_VIDEO=1 + TIDBITS_LIVE_CLIPS=<path> makes round 1 a
        // VIDEO round, so the projector's video surface is reachable at all. It is
        // gated the same way as the board hook and for the same reason: without a
        // hosted video round `currentVideoBookmark` is nil, the big screen renders
        // an ordinary question slide, and a scenario would photograph the wrong
        // thing while passing. Bookmarks are made HERE, exactly as the builder
        // does, so a clip that cannot be referenced never becomes a question.
        // No-op in production.
        if ProcessInfo.processInfo.environment["TIDBITS_LIVE_VIDEO"] == "1",
           let raw = ProcessInfo.processInfo.environment["TIDBITS_LIVE_CLIPS"] {
            var qs: [Question] = []
            var marks: [Data] = []
            for (i, path) in raw.split(separator: ":").enumerated() {
                let url = URL(fileURLWithPath: String(path))
                guard let mark = try? LiveClip.bookmark(for: url) else { continue }
                let answer = url.deletingPathExtension().lastPathComponent
                qs.append(Question(id: UUID().uuidString, prompt: "Clip \(i + 1) — name it",
                                   options: [answer], correctIndex: 0, categoryID: "screen",
                                   difficulty: 3, explanation: "", sourceTitle: "", sourceURL: nil,
                                   templateID: "video", accepted: [answer]))
                marks.append(mark)
            }
            if !qs.isEmpty {
                ev.rounds.append(LiveRound(title: "Video round", format: .typeAnswer,
                                           categoryID: "screen", questions: qs,
                                           videoBookmarks: marks))
            }
        }
        for (i, fmt) in [GameMode.classic, GameMode.oddOneOut].enumerated() {
            ev.rounds.append(await LiveEventStore.buildRound(
                format: fmt, category: .named(i == 0 ? "history" : "science"), count: 5))
        }
        // G1: TIDBITS_LIVE_BUZZ=1 marks round 1 a BUZZ round, so the buzz payload
        // reaches every joiner. The Apple TV's BUZZ button is the reason this
        // exists: it can only be photographed against a host that actually
        // publishes buzz == true, and nothing could make one. No-op in production.
        if ProcessInfo.processInfo.environment["TIDBITS_LIVE_BUZZ"] == "1",
           let first = ev.rounds.indices.first {
            ev.rounds[first].isBuzz = true
        }
        return ev
    }
}

/// Sidebar sections = the top-level verbs (the macOS analog of the iOS tab bar).
/// Settings rides the app menu (⌘,), never a sidebar row.
enum SidebarSection: String, CaseIterable, Identifiable {
    case play, records, leaderboard, create, live
    var id: String { rawValue }
    var title: String {
        switch self {
        case .play: "Play"; case .records: "Records"; case .leaderboard: "Leaderboard"
        case .create: "Create"; case .live: "Tidbits Live"
        }
    }
    var symbol: String {
        switch self {
        case .play: "play.fill"; case .records: "chart.bar.fill"; case .leaderboard: "trophy.fill"
        case .create: "sparkles"; case .live: "megaphone.fill"
        }
    }
}

/// A live-generated (Create) game launch — carries the pre-built question set.
struct CustomLaunch: Identifiable {
    let id = UUID()
    let topic: String
    let questions: [Question]
}

/// Resolved once a member taps "Play" on an Expedition's current stage
/// (docs/CLUB-FEATURES-BUILD.md "Feature 5") — drives the window-root swap
/// into `GameContainerView_macOS`. `LaunchRequest` alone can't carry the
/// campaign context, so this is a small macOS-only wrapper (mirrors the
/// private `ExpeditionStageLaunch` on iOS).
struct ExpeditionStageLaunch_macOS: Identifiable {
    let expedition: Expedition
    let stageIndex: Int
    var id: String { "\(expedition.id)-\(stageIndex)" }
    var stage: ExpeditionStage { expedition.stages.first { $0.index == stageIndex }! }
}

// MARK: - Menu-bar commands (macOS-DESIGN §B1a: ⌘N does the app's primary create)

/// The shell publishes this so the ⌘N menu command can start a game without
/// reaching into ContentView's private @State.
struct NewGameAction { let start: () -> Void }
struct JoinGameAction { let open: () -> Void }
struct JoinGameKey: FocusedValueKey { typealias Value = JoinGameAction }

struct NewGameKey: FocusedValueKey { typealias Value = NewGameAction }
extension FocusedValues {
    var joinGame: JoinGameAction? {
        get { self[JoinGameKey.self] }
        set { self[JoinGameKey.self] = newValue }
    }
    var newGame: NewGameAction? {
        get { self[NewGameKey.self] }
        set { self[NewGameKey.self] = newValue }
    }
}

/// macOS-DESIGN §B2: every command on the Live BUILDER, published so the menu bar
/// can invoke it. One bundle rather than a key per command — the menu items all
/// appear and disappear together, because they all belong to the same surface.
struct LiveBuilderCommands {
    var hasQuestions = false
    var newEvent: () -> Void = {}
    var saveEvent: () -> Void = {}
    var addRound: () -> Void = {}
    var addAudioRound: () -> Void = {}
    var addVideoRound: () -> Void = {}
    var addBoardRound: () -> Void = {}
    var hostLive: () -> Void = {}
    var previewSolo: () -> Void = {}
    var duplicateEvent: () -> Void = {}
    var refreshRepeats: () -> Void = {}
    var showNights: () -> Void = {}
    var importQuestions: () -> Void = {}
    var importQuickQuestions: () -> Void = {}
    var importEvent: () -> Void = {}
    var exportPackage: () -> Void = {}
    var exportEvent: () -> Void = {}
    var exportLibrary: () -> Void = {}
    var exportCSV: () -> Void = {}
    var exportGIFT: () -> Void = {}
    var exportKahoot: () -> Void = {}
    var printQuestionPack: () -> Void = {}
    var printAnswerSheet: () -> Void = {}
}

/// §B2: every command on the host COCKPIT. Published only while a night is being
/// hosted, so the Show menu greys out when there is no show — which is what makes
/// a disabled menu item mean something (§B2.3).
struct LiveShowCommands {
    var canGoBack = false
    var revealed = false
    var onBreak = false
    var scoresShown = false
    var reveal: () -> Void = {}
    var next: () -> Void = {}
    var previous: () -> Void = {}
    var lock: () -> Void = {}
    var skip: () -> Void = {}
    var editQuestion: () -> Void = {}
    var addTime: (Int) -> Void = { _ in }
    var clearTimer: () -> Void = {}
    var toggleHold: () -> Void = {}
    var toggleScores: () -> Void = {}
    var openProjector: () -> Void = {}
    var endNight: () -> Void = {}
    var exportResults: () -> Void = {}
    var exportAnswers: () -> Void = {}
}

struct LiveBuilderKey: FocusedValueKey { typealias Value = LiveBuilderCommands }
struct LiveShowKey: FocusedValueKey { typealias Value = LiveShowCommands }

extension FocusedValues {
    var liveBuilder: LiveBuilderCommands? {
        get { self[LiveBuilderKey.self] }
        set { self[LiveBuilderKey.self] = newValue }
    }
    var liveShow: LiveShowCommands? {
        get { self[LiveShowKey.self] }
        set { self[LiveShowKey.self] = newValue }
    }
}

/// Menu-bar commands: ⌘N replaces File ▸ New with "New Quick Play", ⌘J joins a game.
struct TidbitsCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            NewGameMenuItem()
            NewEventMenuItem()
            JoinGameMenuItem()
        }
        CommandGroup(after: .newItem) { FileCommands() }
        CommandGroup(replacing: .printItem) { PrintCommands() }
        CommandMenu("Event") { EventCommands() }
        CommandMenu("Show") { ShowCommands() }
    }

    /// A Mac user reaches for the menu bar. The Live section carries the same door as
    /// a button, but a hosting-only Live screen is not where someone looks when a
    /// friend reads them a code over the phone.
    private struct JoinGameMenuItem: View {
        @FocusedValue(\.joinGame) private var joinGame
        var body: some View {
            Button("Join a Game…") { joinGame?.open() }
                .keyboardShortcut("j", modifiers: .command)
                .disabled(joinGame == nil)
        }
    }
    private struct NewGameMenuItem: View {
        @FocusedValue(\.newGame) private var newGame
        var body: some View {
            Button("New Quick Play") { newGame?.start() }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(newGame == nil)
        }
    }
    private struct NewEventMenuItem: View {
        @FocusedValue(\.liveBuilder) private var live
        var body: some View {
            Button("New Live Event") { live?.newEvent() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(live == nil)
        }
    }

    /// File ▸ save, import and export. Every one of these is also a button on the
    /// builder — §B2.5: the menu mirrors the surface, it does not hide features.
    private struct FileCommands: View {
        @FocusedValue(\.liveBuilder) private var live
        var body: some View {
            Divider()
            Button("Save Event") { live?.saveEvent() }
                .keyboardShortcut("s", modifiers: .command).disabled(live == nil)
            Button("Duplicate Event") { live?.duplicateEvent() }.disabled(live == nil)
            Button("Swap Questions the Room Has Heard") { live?.refreshRepeats() }
            Button("Nights You've Run…") { live?.showNights() }   // A2.12 (everything-lives-in-a-menu)
                .disabled(live?.hasQuestions != true)
            Menu("Import") {
                Button("Event or Package…") { live?.importEvent() }
                Button("Questions (CSV, GIFT, Aiken)…") { live?.importQuestions() }
                Button("SpeedQuizzing Folder…") { live?.importQuickQuestions() }
            }
            .disabled(live == nil)
            Menu("Export") {
                Button("Package (with media)…") { live?.exportPackage() }
                Button("Event as JSON…") { live?.exportEvent() }
                Divider()
                Button("Questions as CSV…") { live?.exportCSV() }
                    .disabled(live?.hasQuestions != true)
                Button("Questions as GIFT…") { live?.exportGIFT() }
                    .disabled(live?.hasQuestions != true)
                Button("For Kahoot (.xlsx)…") { live?.exportKahoot() }
                    .disabled(live?.hasQuestions != true)
                Divider()
                Button("Question Library as Bank…") { live?.exportLibrary() }
            }
            .disabled(live == nil)
        }
    }

    private struct PrintCommands: View {
        @FocusedValue(\.liveBuilder) private var live
        @FocusedValue(\.liveShow) private var show
        var body: some View {
            Button("Print Question Pack…") { live?.printQuestionPack() }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(live?.hasQuestions != true)
            Button("Print Answer Sheets…") { live?.printAnswerSheet() }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(live?.hasQuestions != true)
            Button("Export Standings as CSV…") { show?.exportResults() }
                .disabled(show == nil)
            Button("Export Answer Sheet as CSV…") { show?.exportAnswers() }.disabled(show == nil)
        }
    }

    /// The Event menu — authoring. Lives only while the builder is frontmost.
    private struct EventCommands: View {
        @FocusedValue(\.liveBuilder) private var live
        @FocusedValue(\.liveShow) private var show
        /// Authoring is dead while a night is ON — you do not add a round to the
        /// event you are in the middle of running. Measured: without this the
        /// Event menu stayed fully live behind the cockpit.
        private var off: Bool { live == nil || show != nil }
        var body: some View {
            Button("Add Round") { live?.addRound() }
                .keyboardShortcut("r", modifiers: .command).disabled(off)
            Menu("Add Special Round") {
                Button("Audio Round…") { live?.addAudioRound() }.disabled(off)
                Button("Video Round…") { live?.addVideoRound() }.disabled(off)
                Button("Pick-a-Category Board…") { live?.addBoardRound() }.disabled(off)
            }
            .disabled(off)
            Divider()
            Button("Preview Solo") { live?.previewSolo() }
                .disabled(off || live?.hasQuestions != true)
            Button("Host Live") { live?.hostLive() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(off || live?.hasQuestions != true)
        }
    }

    /// The Show menu — running the night. Every control in the cockpit appears
    /// here, and the whole menu is dead when no night is being hosted.
    private struct ShowCommands: View {
        @FocusedValue(\.liveShow) private var show
        var body: some View {
            Button(show?.revealed == true ? "Next Question" : "Reveal Answer") {
                if show?.revealed == true { show?.next() } else { show?.reveal() }
            }
            .keyboardShortcut(.return, modifiers: [])
            .disabled(show == nil)
            Button("Lock Answers") { show?.lock() }
                .keyboardShortcut("l", modifiers: .command).disabled(show == nil)
            Button("Skip Question") { show?.skip() }
                .keyboardShortcut(.rightArrow, modifiers: .command).disabled(show == nil)
            Button("Previous Question") { show?.previous() }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .disabled(show?.canGoBack != true)
            Button("Edit This Question…") { show?.editQuestion() }
                .keyboardShortcut("e", modifiers: .command).disabled(show == nil)
            Divider()
            Button("Add 30 Seconds") { show?.addTime(30) }.disabled(show == nil)
            Button("Add 15 Seconds") { show?.addTime(15) }.disabled(show == nil)
            Button("Clear Timer") { show?.clearTimer() }.disabled(show == nil)
            Divider()
            Button(show?.scoresShown == true ? "Hide Standings" : "Show Standings") { show?.toggleScores() }
                .disabled(show == nil)
            Button(show?.onBreak == true ? "Resume the Night" : "Hold the Night") { show?.toggleHold() }
                .keyboardShortcut("b", modifiers: .command).disabled(show == nil)
            Divider()
            ProjectorElementsMenu()
            Button("Open Projector Window") { show?.openProjector() }
                .keyboardShortcut("p", modifiers: [.command, .option])
                .disabled(show == nil)
            Divider()
            StingerMenu()
            Divider()
            Button("End the Night") { show?.endNight() }.disabled(show == nil)
        }
    }

    /// §A8.7's projector switches, in the menu bar as well as the cockpit — this is
    /// the list a host reaches for mid-show to quieten the big screen.
    private struct ProjectorElementsMenu: View {
        @FocusedValue(\.liveShow) private var show
        var body: some View {
            // Each CHILD is gated, not just the Menu. `.disabled` on a Menu leaves
            // the parent item enabled while any child is enabled, so this submenu
            // measured as live with no night running (§B2.3).
            Menu("Big Screen Shows") {
                ForEach(LiveProjectorElements.all) { e in
                    Toggle(e.title, isOn: Binding(
                        get: { LiveProjectorElements.shared.shows(e.id) },
                        set: { LiveProjectorElements.shared.set(e.id, shown: $0) }))
                        .disabled(show == nil)
                }
                Divider()
                Button("Show Everything") { LiveProjectorElements.shared.showEverything() }
                    .disabled(show == nil || LiveProjectorElements.shared.hiddenCount == 0)
                Divider()
                ProjectorThemePicker()
            }
            .disabled(show == nil)
        }
    }

    private struct StingerMenu: View {
        @FocusedValue(\.liveShow) private var show
        var body: some View {
            Menu("Play Sound") {
                ForEach(LiveSFXBoard.Stinger.allCases) { s in
                    Button(s.label) { LiveSFXBoard.shared.play(s) }
                        .keyboardShortcut(s.shortcut, modifiers: [])
                        .disabled(show == nil)
                }
            }
            .disabled(show == nil)
        }
    }
}

/// `sheet(item:)` needs an Identifiable, and a bare String isn't one.
private struct SharedItemID_macOS: Identifiable {
    let id: String
}
#endif
