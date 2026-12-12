#if os(iOS)
import SwiftUI
import SwiftData

/// iPhone/iPad root. Three content tabs (Play / Records / Create) — the
/// tab bar is reserved for verbs; settings would be a toolbar sheet, not
/// a tab. One NavigationStack per tab, paths owned by AppStore.
struct ContentView_iOS: View {
    @Environment(AppStore.self) private var store
    @Environment(\.modelContext) private var modelContext
    @State private var showPaywall = false

    var body: some View {
        @Bindable var store = store
        TabView(selection: $store.selectedTab) {
            Tab("Play", systemImage: "play.fill", value: AppStore.Tab.play) {
                NavigationStack(path: $store.playPath) { HomeView() }
            }
            Tab("Records", systemImage: "chart.bar.fill", value: AppStore.Tab.records) {
                NavigationStack(path: $store.recordsPath) { RecordsView() }
            }
            Tab("Create", systemImage: "wand.and.stars", value: AppStore.Tab.create) {
                NavigationStack(path: $store.createPath) { CreateQuizView() }
            }
        }
        .onChange(of: store.inbox) { _, _ in handleInbox() }
        .onAppear {
            DebugHooks.seedRecordsIfRequested(modelContext)
            handleInbox()
            if let tab = DebugHooks.initialTab { store.selectedTab = tab }
        }
        // A sheet set during the first layout pass gets swallowed; a short-delayed task
        // presents it reliably (screenshot observability only).
        .task { if DebugHooks.showPaywall { try? await Task.sleep(for: .milliseconds(400)); showPaywall = true } }
        .task {
            // A relevance sweep is a headless run that happens to need the app: it
            // wants the bundled corpus and the shipped assembly, not the UI.
            if let path = DebugHooks.createSweepPath {
                await QuestionProvider.shared.sweepCreate(
                    path: path, corpusOnly: DebugHooks.createSweepCorpusOnly)
            }
            if let games = DebugHooks.playthroughGames {
                await PlaySweep.run(games: games, modes: DebugHooks.playSweepModes,
                                    categories: DebugHooks.playSweepCategories,
                                    style: PlaySweep.Style(rawValue: DebugHooks.playthroughStyle) ?? .correct)
            }
            if let games = DebugHooks.playSweepGames {
                await QuestionProvider.shared.sweepPlay(
                    games: games, modes: DebugHooks.playSweepModes,
                    categories: DebugHooks.playSweepCategories)
            }
        }
        .sheet(isPresented: $showPaywall) { ClubPaywallView().environment(EntitlementStore.shared) }
        // sheet(item:) not isPresented: — the id and the presentation must arrive in the
        // same state change, or a second link races the first sheet's dismissal.
        .sheet(item: Binding(get: { store.pendingItemID.map(SharedItemID.init) },
                             set: { store.pendingItemID = $0?.id })) { item in
            SharedItemView(id: item.id)
        }
    }

    private func handleInbox() {
        if let id = DebugHooks.openItemID { store.pendingItemID = id }
        // An App Intent runs before the scene exists on a cold launch, so it leaves its
        // request in IntentInbox rather than touching the router (see IntentInbox).
        if let fromIntent = IntentInbox.take() { store.post(fromIntent) }
        for link in store.drainInbox() {
            switch link {
            case .daily:
                store.selectedTab = .play
                // Previously this only switched TABS: `tidbits://daily` landed you on Home
                // and left you to find the card. macOS has started the round from the same
                // link all along.
                store.pendingLaunch = LaunchRequest(mode: .daily, category: .named("mixed"))
            case .topic, .category:
                store.selectedTab = .play
            case .quiz(let id):
                // Create owns saved quizzes, so a share link lands there and the
                // view picks the id up from the store (never mutate nav from
                // outside the view tree).
                store.pendingSharedQuizID = id
                store.selectedTab = .create
            case .item(let id):
                // A single shared question belongs to no tab — it is a thing someone
                // sent you, so it opens over wherever you were and dismisses back.
                store.pendingItemID = id
            case .surprise:
                store.selectedTab = .play
                store.pendingLaunch = store.surpriseMe()
            case .live(let code):
                // The projector's QR. Home opens the join screen with the code in it.
                store.selectedTab = .play
                store.pendingLiveJoinCode = code
            case .package:
                break   // a host's package; only the Mac has a builder to open it in
            }
        }
    }
}

/// `sheet(item:)` needs an Identifiable, and a bare String isn't one.
private struct SharedItemID: Identifiable {
    let id: String
}
#endif
