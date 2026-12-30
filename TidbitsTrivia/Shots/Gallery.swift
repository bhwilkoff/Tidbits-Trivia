#if SHOTS
import SwiftUI
import SwiftData

/// A sheet or a screen deep in a flow, opened by `APP_SHOW` with the roster's name for it (tools/shots.json).
/// Each is the real view, with invented data, shown the way the app shows it.
struct GalleryScreen {
    enum Kind { case page, sheet, cover }
    let kind: Kind
    let make: @MainActor (GalleryData) -> AnyView

    static func page<V: View>(@ViewBuilder _ make: @escaping @MainActor (GalleryData) -> V) -> GalleryScreen {
        .init(kind: .page) { AnyView(make($0)) }
    }
    static func sheet<V: View>(@ViewBuilder _ make: @escaping @MainActor (GalleryData) -> V) -> GalleryScreen {
        .init(kind: .sheet) { AnyView(make($0)) }
    }
    static func cover<V: View>(@ViewBuilder _ make: @escaping @MainActor (GalleryData) -> V) -> GalleryScreen {
        .init(kind: .cover) { AnyView(make($0)) }
    }
}

/// What the launch seeded, for the views that take it as an argument.
struct GalleryData {
    let records: [GameRecord]
    let scores: [MarathonScore]
    let stories: [SeenStory]
    let quizzes: [SavedQuizRecord]
}

/// A sheet or cover is shown over the app's own first screen; a page stands in a navigation stack.
struct GalleryRoot: View {
    let name: String
    @Query(sort: \GameRecord.date, order: .reverse) private var records: [GameRecord]
    @Query(sort: \MarathonScore.date, order: .reverse) private var scores: [MarathonScore]
    @Query(sort: \SeenStory.lastSeen, order: .reverse) private var stories: [SeenStory]
    @Query private var quizzes: [SavedQuizRecord]
    @State private var shown = false

    private var data: GalleryData { .init(records: records, scores: scores, stories: stories, quizzes: quizzes) }

    var body: some View {
        if let screen = Gallery.screens[name] {
            if screen.kind == .page {
                NavigationStack { screen.make(data) }
            } else {
                over(screen).task {
                    try? await Task.sleep(for: .milliseconds(500))
                    shown = true
                }
            }
        } else {
            Text("NO SUCH SCREEN: \(name)").font(.largeTitle)
        }
    }

    @ViewBuilder private func over(_ screen: GalleryScreen) -> some View {
        #if os(tvOS)
        Tidbits.Palette.bg.ignoresSafeArea().fullScreenCover(isPresented: $shown) { screen.make(data) }
        #elseif os(macOS)
        ContentView_macOS().sheet(isPresented: $shown) { screen.make(data) }
        #else
        if screen.kind == .cover {
            ContentView_iOS().fullScreenCover(isPresented: $shown) { screen.make(data) }
        } else {
            ContentView_iOS().sheet(isPresented: $shown) { screen.make(data) }
        }
        #endif
    }
}

@MainActor enum Gallery {
    static var screens: [String: GalleryScreen] { platform }

    private static var night: NightPlan { .quick }
    private static var mixed: TriviaCategory { .named("mixed") }
    private static var expedition: Expedition { Expedition.all[0] }

    #if os(iOS)
    private static let platform: [String: GalleryScreen] = [
        "MarathonHistoryView": .sheet { _ in MarathonHistoryView() },
        "MarathonResultsView": .cover { d in
            if let score = d.scores.first { MarathonResultsView(score: score, onDone: {}) }
        },
        "NightEntrySheet": .sheet { _ in NightEntrySheet(onStart: {}, onJoin: {}) },
        "NightContainerView": .cover { _ in NightContainerView(plan: night, category: mixed) },
        "QuickMatchContainer": .cover { _ in QuickMatchContainer() },
        "LiveJoinView": .cover { _ in LiveJoinView() },
        "LiveRemoteView": .sheet { _ in LiveRemoteView(initialCode: "WXYZ") },
        "CustomGameContainer": .cover { _ in
            CustomGameContainer(topic: "Rivers and planets", questions: ShotsData.questions)
        },
        "SharedQuizSheet": .sheet { _ in SharedQuizSheet(quiz: ShotsData.quiz, onPlay: {}) },
        "AllQuizzesView": .page { _ in AllQuizzesView() },
        "DuelGameContainer": .cover { _ in
            DuelGameContainer(duelId: "shots-d1", questions: ShotsData.questions, onDone: {})
        },
        "DuelsView": .page { _ in DuelsView() },
        "LeaderboardView": .page { _ in LeaderboardView() },
        "DailyBoardView": .sheet { _ in
            DailyBoardView(day: QuestionProvider.dayKey(), myScore: 610, myMarks: "1111101")
        },
        "GameRecapSheet": .sheet { d in
            if let record = d.records.first(where: { !$0.answers.isEmpty }) { GameRecapSheet(record: record) }
        },
        "DomainDrillSheet": .sheet { d in DomainDrillSheet(categoryID: "science", records: d.records) },
        "BestAttemptsSheet": .sheet { d in BestAttemptsSheet(mode: .classic, records: d.records, onOpen: { _ in }) },
        "AllGamesSheet": .sheet { d in AllGamesSheet(records: d.records, onOpen: { _ in }) },
        "StoryDetailSheet": .sheet { d in
            if let story = d.stories.first { StoryDetailSheet(story: story, onFavorite: {}) }
        },
        "StoryReaskContainer": .cover { _ in StoryReaskContainer(question: ShotsData.questions[0], onDone: {}) },
    ]
    #elseif os(macOS)
    private static var liveEvent: LiveEvent {
        LiveEvent(name: "Tuesday Night", venue: "The Juniper Room", rounds: [
            LiveRound(title: "Warm up", format: .classic, categoryID: "mixed", questions: ShotsData.questions),
        ])
    }
    private static var teams: [LiveTeam] {
        [LiveTeam(name: "The Otters", score: 42), LiveTeam(name: "Quiz Sprouts", score: 42), LiveTeam(name: "Late Bloomers", score: 31)]
    }
    private static let coordinator = LiveHostCoordinator()
    private static let net = LiveHostNet()

    private static let platform: [String: GalleryScreen] = [
        "ExpeditionsHubView_macOS": .sheet { _ in ExpeditionsHubView_macOS { _, _ in } },
        "StoryArchiveView_macOS": .sheet { _ in StoryArchiveView_macOS() },
        "KnowledgeAtlasView_macOS": .sheet { _ in KnowledgeAtlasView_macOS { _ in } },
        "MarathonHistoryView_macOS": .sheet { _ in MarathonHistoryView_macOS() },
        "GameContainerView_macOS": .page { _ in
            GameContainerView_macOS(request: LaunchRequest(mode: .classic, category: mixed)) {}
        },
        "MacLiveJoinView_macOS": .page { _ in MacLiveJoinView_macOS(onClose: {}) },
        "ClubPaywallView_macOS": .sheet { _ in ClubPaywallView_macOS() },
        "OnboardingSheet_macOS": .sheet { _ in OnboardingSheet_macOS {} },
        "HomeView_macOS": .page { _ in
            HomeView_macOS(onPlay: { _ in }, onNight: { _ in }, onJoinNight: {}, onVersus: { _ in }, onParty: {},
                           onExpedition: { _, _ in })
        },
        "RecordsView_macOS": .page { _ in RecordsView_macOS { _ in } },
        "LeaderboardView_macOS": .page { _ in LeaderboardView_macOS() },
        "CreateView_macOS": .page { _ in CreateView_macOS { _, _ in } },
        "LiveBuilderView_macOS": .page { _ in LiveBuilderView_macOS(onPreview: { _ in }, onHost: { _ in }) },
        "SharedItemView_macOS": .sheet { _ in SharedItemView_macOS(id: ShotsData.sharedItemID) },
        "ExpeditionMapView_macOS": .sheet { _ in
            ExpeditionMapView_macOS(expedition: expedition, isClub: true, progress: nil, hasCertificate: false) { _ in }
        },
        "CustomizeSheet_macOS": .sheet { _ in
            CustomizeSheet_macOS(initial: LaunchRequest(mode: .classic, category: mixed), presets: [],
                                 onStart: { _ in }, onSave: { _ in }, onDelete: { _ in })
        },
        "DailyArchiveSheet_macOS": .sheet { _ in DailyArchiveSheet_macOS { _ in } },
        "NightSetupSheet_macOS": .sheet { _ in NightSetupSheet_macOS { _, _ in } },
        "MultiplayerSheet_macOS": .sheet { _ in MultiplayerSheet_macOS(recentAccuracy: 0.6) { _ in } },
        "ClubHubView_macOS": .sheet { _ in
            ClubHubView_macOS(onStartWeakSpot: {}, onStartMarathon: {}, onOpenLinkWall: {}, onExpedition: { _, _ in },
                              onPlay: { _ in })
        },
        "LinkWallView_macOS": .sheet { _ in LinkWallView_macOS(day: QuestionProvider.dayKey()) },
        "LiveLibraryPicker_macOS": .sheet { _ in LiveLibraryPicker_macOS(library: LiveLibraryStore(), onAdd: { _ in }, onClose: {}) },
        "LiveQuestionEditor_macOS": .sheet { _ in
            LiveQuestionEditor_macOS(question: ShotsData.questions[0], format: .classic, onSave: { _, _, _, _ in }, onCancel: {})
        },
        "LiveNightsSheet_macOS": .sheet { _ in LiveNightsSheet_macOS(onClose: {}) },
        "TieBreakSheet_macOS": .sheet { _ in
            TieBreakSheet_macOS(teams: Array(teams.prefix(2)), onResolve: { _, _ in }, onPickWinner: { _ in })
        },
        "MarathonResultsView_macOS": .sheet { d in
            if let score = d.scores.first { MarathonResultsView_macOS(score: score, onDone: {}) }
        },
        "RecapSheet_macOS": .sheet { d in
            if let record = d.records.first(where: { !$0.answers.isEmpty }) { RecapSheet_macOS(record: record) }
        },
        "DomainSheet_macOS": .sheet { d in DomainSheet_macOS(categoryID: "science", records: d.records) },
        "BestsSheet_macOS": .sheet { d in BestsSheet_macOS(mode: .classic, records: d.records, onOpen: { _ in }) },
        "AllGamesSheet_macOS": .sheet { d in AllGamesSheet_macOS(records: d.records, onOpen: { _ in }) },
        "DailyBoardContent": .sheet { _ in
            DailyBoardContent(day: QuestionProvider.dayKey(), myScore: 610, myMarks: "1111101")
                .frame(width: 520, height: 640)
        },
        "StoryDetailSheet_macOS": .sheet { d in
            if let story = d.stories.first { StoryDetailSheet_macOS(story: story, onFavorite: {}, onReask: { _ in }) }
        },
        "StoryReaskContainer_macOS": .sheet { _ in
            StoryReaskContainer_macOS(question: ShotsData.questions[0], onDone: {})
        },
        "SettingsView_macOS": .page { _ in SettingsView_macOS() },
        "LiveBigScreen_macOS": .page { _ in LiveBigScreen_macOS().environment(coordinator) },
        "AnswerSheetPage": .page { _ in ScrollView { AnswerSheetPage(event: liveEvent) } },
        "QuestionPackPage": .page { _ in ScrollView { QuestionPackPage(event: liveEvent) } },
        "ResultsPage": .page { _ in ScrollView { ResultsPage(name: "Tuesday Night", standings: teams) } },
        "ContentView_macOS": .page { _ in ContentView_macOS() },
        "LiveHostView_macOS": .page { _ in
            let session = LiveHostSession(event: liveEvent)
            let _ = { coordinator.session = session; coordinator.net = net }()
            LiveHostView_macOS(session: session, net: net, onClose: {}).environment(coordinator)
        },
        "VersusResultsView_macOS": .page { _ in
            VersusResultsView_macOS(match: BotMatch(bots: [.regular]), game: GameEngine(), onRematch: {}, onDone: {})
        },
    ]
    #else
    private static let platform: [String: GalleryScreen] = [
        "TVCustomizePicker": .cover { _ in TVCustomizePicker(initialMode: .classic) { _, _ in } },
        "TVDailyArchive": .cover { _ in TVDailyArchive { _ in } },
        "TVMarathonChoiceView": .cover { _ in
            TVMarathonChoiceView(run: nil, onResume: {}, onStartOver: {}, onCancel: {})
        },
        "TVQuizDetail": .cover { d in
            if let record = d.quizzes.first { TVQuizDetail(record: record, onPlay: {}, onDeleted: {}) }
        },
        "TVGameRecapView": .cover { d in
            if let record = d.records.first(where: { !$0.answers.isEmpty }) { TVGameRecapView(record: record) }
        },
        "LeaderboardView_tvOS": .page { _ in LeaderboardView_tvOS() },
        "StoryDetailView_tvOS": .cover { d in
            if let story = d.stories.first { StoryDetailView_tvOS(story: story, onFavorite: {}, onReask: { _ in }) }
        },
        "StoryReaskContainer_tvOS": .cover { _ in StoryReaskContainer_tvOS(question: ShotsData.questions[0], onDone: {}) },
        "TVExpeditionMapView": .cover { _ in
            TVExpeditionMapView(expedition: expedition, isClub: true, progress: nil, hasCertificate: false) { _ in }
        },
        "TVMarathonResultsView": .cover { d in
            if let score = d.scores.first { TVMarathonResultsView(score: score, onDone: {}) }
        },
        "TVMarathonHistoryView": .cover { _ in TVMarathonHistoryView() },
    ]
    #endif
}
#endif
