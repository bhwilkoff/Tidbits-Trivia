import SwiftUI
import SwiftData

@main
struct TidbitsTriviaApp: App {
    @State private var store = AppStore()
    @State private var gameCenter = GameCenterManager.shared
    #if os(iOS)
    /// Captures the APNs device token (docs/PUSH-CONTRACT.md). Inert until the owner
    /// enables the Push capability on the App ID.
    @UIApplicationDelegateAdaptor(PushManager.self) private var pushDelegate
    #endif
    #if os(macOS)
    /// Shares the active Tidbits Live host session between the cockpit and the
    /// projector (big-screen) windows (§A1.1).
    @State private var liveCoordinator = LiveHostCoordinator()
    #endif
    /// One container shared across scenes (the Mac Settings scene resets records
    /// through the SAME store as the main window).
    private let modelContainer = TidbitsTriviaApp.makeModelContainer()

    init() {
        #if SHOTS
        ShotsEnv.prepare(modelContainer.mainContext)
        #endif
        URLCache.shared = URLCache(memoryCapacity: 50_000_000, diskCapacity: 200_000_000)
        // Before the first render: a fresh simulator install otherwise opens on the
        // first-run walkthrough, which is what the Home + Create store shots came back as.
        if DebugHooks.skipOnboarding { UserDefaults.standard.set(true, forKey: "tidbits.hasOnboarded") }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .qaLabel()                                 // TIDBITS_QA_LABEL; absent unless set
                .appliesAppearanceSetting()                // DARK-MODE-DESIGN §7: System / Light / Dark
                .environment(store)
                .environment(gameCenter)
                #if os(macOS)
                .environment(liveCoordinator)
                #endif
                .tint(Tidbits.Palette.accent)
                .environment(PlayerIdentityStore.shared)
                .environment(EntitlementStore.shared)
                .task {
                    #if !SHOTS
                    gameCenter.authenticate()
                    #endif
                    StoreKitStore.shared.start()                   // install the local (StoreKit) Club check + listen for renewals
                    // Seed BEFORE bootstrap: on macOS the awaited network bootstrap can take
                    // longer than a screenshot capture waits, so a seed placed after it had
                    // simply not run yet and Records rendered "0 days". Seeding first also
                    // short-circuits bootstrap entirely for screenshot runs (it returns early
                    // once seeded), which makes the capture deterministic and offline.
                    if let n = DebugHooks.seedRecords, n > 0 { DebugHooks.applyIdentitySeed(n) }
                    await PlayerIdentityStore.shared.bootstrap()   // stable uid → portable profile
                    await EntitlementStore.shared.refresh()        // Club status (local store || web entitlement)
                }
                #if os(macOS)
                .task {   // design-observability: render the cockpit to a PNG + exit (never in normal use)
                    if let path = ProcessInfo.processInfo.environment["TIDBITS_SNAPSHOT"] {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        LiveCockpitSnapshot.writePNG(to: path)
                        exit(0)
                    }
                    // The PROJECTOR, every state x every size x elements on/off,
                    // as PNGs — the offline sim the overlap fix is measured on.
                    if let dir = ProcessInfo.processInfo.environment["TIDBITS_PROJECTOR_SNAPSHOT"] {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        await LiveProjectorSnapshot.writePNGs(to: dir)
                        exit(0)
                    }
                }
                #endif
                // .onOpenURL fires for BOTH custom schemes and Universal
                // Links on iOS 17+. Route into the inbox, never directly.
                .onOpenURL { url in
                    // ONE parser for custom-scheme AND https shapes (DeepLink.parse) —
                    // switching on `url.host` here dropped every Universal Link.
                    if let link = DeepLink.parse(url) { store.post(link) }
                }
        }
        .modelContainer(modelContainer)
        #if os(macOS)
        .commands { TidbitsCommands() }   // ⌘N → New Quick Play (§B1a)
        // Resize freely down to the content's min — WITHOUT this the default
        // (.automatic) lets fixed content sizes fight the window drag (the
        // cockpit + projector felt "stuck" when resizing).
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1180, height: 760)
        #endif

        #if os(macOS)
        Settings {
            SettingsView_macOS()
                .environment(gameCenter)
                .environment(PlayerIdentityStore.shared)   // CRASH FIX: the Settings scene does NOT inherit the
                .environment(store)                        // WindowGroup's .environment injections — a missing
                .environment(EntitlementStore.shared)      // @Environment(PlayerIdentityStore) was a fatal crash on open.
                .tint(Tidbits.Palette.accent)              // Same rule for the Club paywall's EntitlementStore.
                .appliesAppearanceSetting()                // the Settings scene inherits nothing: apply it here too
        }
        .modelContainer(modelContainer)

        // The Tidbits Live projector output — its own window; drag to the
        // second display. Reads the shared host session (§A1.1/A1.2).
        //
        // `Window`, NOT `WindowGroup`. A WindowGroup permits unlimited instances,
        // so every `openWindow(id:)` opened ANOTHER projector: hosting three
        // nights left three windows, macOS restored them all on the next launch,
        // and a measured session had six stacked up behind the main window. A
        // projector is a single physical screen — the scene should be singular
        // too, and `Window` makes `openWindow` focus the existing one instead.
        //
        // Restoration is off for the same reason: a projector belongs on screen
        // only while a night is being hosted. Reopening it at launch, with no
        // session to show, is how the app came back up on the idle splash
        // ("The host will start the night shortly") with no host anywhere.
        Window("Tidbits Live", id: "tidbits-bigscreen") {
            LiveBigScreen_macOS()
                .environment(liveCoordinator)
                .tint(Tidbits.Palette.accent)
                .projectorAppearance()                     // the HOST's projector setting, not the laptop's (§6, D6)
        }
        .modelContainer(modelContainer)
        .windowResizability(.contentMinSize)   // projector must resize to any display
        .defaultSize(width: 1280, height: 720)
        .restorationBehavior(.disabled)
        #endif
    }

    /// Plain on-disk store with an in-memory fallback so the app ALWAYS
    /// launches. NOTE: a real Apple TV needs an App Group `ModelConfiguration`
    /// here (Application Support isn't writable on tvOS hardware — Decision
    /// 017). That path is deferred to the tvOS milestone because
    /// `groupContainer:` *traps* (not throws) when the App Group entitlement
    /// isn't present, so it can't ship before the entitlement is configured.
    static func makeModelContainer() -> ModelContainer {
        let schema = Schema([GameRecord.self, MissedFact.self, DailyStreak.self, CalibrationTally.self, SeenStory.self,
                             MarathonRun.self, MarathonScore.self,
                             ExpeditionProgress.self, ExpeditionCertificate.self,
                             LinkWallResult.self, SavedQuizRecord.self])
        #if SHOTS
        // A capture build keeps nothing: every launch starts from the same invented records.
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        #else
        #if os(tvOS)
        // Application Support is NOT writable on real Apple TV (Decision 017;
        // the simulator is lenient and won't catch it). Persist in Caches,
        // which IS writable on device. (An App Group store would survive
        // cache purges — add it with the entitlement later.)
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let url = caches.appendingPathComponent("tidbits.store")
            if let c = try? ModelContainer(for: schema, configurations: ModelConfiguration(url: url)) {
                return c
            }
        }
        #else
        if let plain = try? ModelContainer(for: schema) { return plain }
        #endif
        return try! ModelContainer(
            for: schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        #endif
    }
}

/// One entry point, two native view trees. Core/ is shared; the
/// experience is not.
struct RootView: View {
    var body: some View {
        #if SHOTS
        if let name = ShotsEnv.show {
            GalleryRoot(name: name)
        } else {
            app
        }
        #else
        app
        #endif
    }

    @ViewBuilder private var app: some View {
        #if os(tvOS)
        // tvOS is dark in every mode (tvOS-DESIGN §5.1, DARK-MODE-DESIGN D7). The
        // views draw TVTheme themselves; this makes the SYSTEM pieces (alerts, the
        // keyboard, the Sign in with Apple sheet) dark to match.
        ContentView_tvOS().preferredColorScheme(.dark)
        #elseif os(macOS)
        ContentView_macOS()
        #else
        ContentView_iOS()
        #endif
    }
}


/// Applies the Settings > Appearance choice (stored under `tidbits.appearance`, so
/// `-tidbits.appearance dark` forces it from a launch argument).
///
/// Not `.preferredColorScheme`: going back to `nil` (System) from an explicit value
/// does not reliably release the override, which would leave "System" stuck on the
/// last pick. The window/app appearance is set directly instead, which also covers
/// sheets, alerts and system pickers in one place. tvOS has no setting (always dark).
private struct AppearanceSetting: ViewModifier {
    @AppStorage(Appearance.storageKey) private var raw = Appearance.system.rawValue
    private var appearance: Appearance { Appearance(rawValue: raw) ?? .system }

    func body(content: Content) -> some View {
        content
            .onAppear { apply() }
            .task { apply() }                      // again once the window surely exists
            .onChange(of: raw) { apply() }
    }

    private func apply() {
        #if os(iOS)
        let style: UIUserInterfaceStyle = switch appearance {
        case .system: .unspecified
        case .light:  .light
        case .dark:   .dark
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows { window.overrideUserInterfaceStyle = style }
        }
        #elseif os(macOS)
        NSApp.appearance = switch appearance {
        case .system: nil
        case .light:  NSAppearance(named: .aqua)
        case .dark:   NSAppearance(named: .darkAqua)
        }
        #endif
    }
}

private extension View {
    func appliesAppearanceSetting() -> some View { modifier(AppearanceSetting()) }
}

/// The QA bench banner (TIDBITS_QA_LABEL).
///
/// Applied at the app root so it survives every navigation — a label that disappears
/// once the harness pushes a screen would be gone exactly when you most want to know
/// what the device is doing. `overlay`, never a layout change: it must not be able to
/// move the UI under test, or the thing being photographed is not the shipping layout.
private extension View {
    @ViewBuilder func qaLabel() -> some View {
        if let text = DebugHooks.qaLabel {
            self.overlay(alignment: .top) {
                Text(text)
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 5)
                    .background(Capsule().fill(Tidbits.Palette.coral))
                    .padding(.top, 2)
                    .allowsHitTesting(false)               // never steals a tap under test
                    .accessibilityHidden(true)
            }
        } else {
            self
        }
    }
}
