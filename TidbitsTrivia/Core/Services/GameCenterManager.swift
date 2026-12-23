import SwiftUI
import GameKit
#if canImport(UIKit)
import UIKit   // GKGameCenterViewController / UIApplication presentation (iOS + tvOS)
#elseif canImport(AppKit)
import AppKit   // GKDialogController presentation (macOS)
#endif

/// Game Center bridge — authentication, leaderboard submission, achievement
/// reporting, the access point, and the dashboard. Every method is a safe no-op
/// until the player is authenticated, so the single-player build runs without a
/// provisioning profile and nothing here crashes before Game Center is enabled
/// in App Store Connect.
///
/// IDs below MUST match the leaderboards/achievements created in App Store
/// Connect verbatim (see docs/GAME-CENTER-SETUP.md).
@Observable
@MainActor
final class GameCenterManager {
    static let shared = GameCenterManager()

    private(set) var isAuthenticated = false

    /// Leaderboard IDs — create these in App Store Connect (Features → Game Center).
    enum Leaderboard {
        static let classicHigh = "tidbits.classic.high"
        /// Resets weekly; challenges are built on it (Decision 070).
        static let classicWeekly = "tidbits.classic.weekly"
        static let dailyStreak = "tidbits.daily.streak"
    }

    /// Achievement IDs — create these in App Store Connect with matching ids.
    enum Achievement {
        static let firstGame    = "tidbits.ach.firstgame"   // play your first game
        static let perfectRound = "tidbits.ach.perfect"     // a flawless round (≥7 Qs)
        static let century      = "tidbits.ach.century"     // 100 lifetime correct (progress)
        static let streak7      = "tidbits.ach.streak7"     // 7-day daily streak (progress)
        static let streak30     = "tidbits.ach.streak30"    // 30-day daily streak (progress)
        static let fullPie      = "tidbits.ach.fullpie"     // all 7 knowledge wedges (progress)
        static let sharpshooter = "tidbits.ach.sharp"       // a Stake round where every chip landed
        static let explorer     = "tidbits.ach.explorer"    // play 10 distinct game modes (progress)
        static let scholar      = "tidbits.ach.scholar"     // 1,000 lifetime correct (progress)
    }

    /// Activity IDs (App Store Connect, tools/gc_challenges.py).
    enum Activity {
        static let classic = "tidbits.activity.classic"
    }

    // Game Center challenges: friends compete on the Classic leaderboard. The system
    // drives the whole flow; the app only receives "Play" (the activity on that
    // leaderboard) and starts a game.
    private let challengeListener = ChallengeListener()
    /// Set when the player taps "Play" on a challenge; the home screen consumes it.
    private(set) var pendingChallengeMode: GameMode?
    func consumePendingChallenge() -> GameMode? {
        defer { pendingChallengeMode = nil }
        return pendingChallengeMode
    }
    fileprivate func routeChallenge(_ mode: GameMode) { pendingChallengeMode = mode }

    // MARK: Authentication

    /// Set ONCE at app launch. GameKit calls the handler several times during
    /// init; on a not-signed-in device it hands back a view controller to present.
    func authenticate() {
        // TIDBITS_NO_GAMECENTER=1 — skip auth entirely. On a headless dev box (no GUI
        // Simulator to click with) GameKit's full-screen "Welcome to Game Center" sheet sits
        // on top of the app and makes every `simctl io screenshot` useless. No-op in
        // production; this is the flag that keeps tvOS screens observable.
        guard !DebugHooks.skipGameCenter else { return }
        GKLocalPlayer.local.authenticateHandler = { [weak self] viewController, error in
            guard let self else { return }
            if let viewController {
                #if canImport(UIKit)
                Self.topViewController()?.present(viewController, animated: true)
                #endif
                // macOS: GameKit presents its own sign-in window off this handler;
                // presenting the NSViewController via GKDialogController is a
                // tracked parity item.
                _ = viewController
                return
            }
            self.isAuthenticated = GKLocalPlayer.local.isAuthenticated
            if let error {
                print("[GameCenter] auth: \(error.localizedDescription)")
                return
            }
            if self.isAuthenticated {
                self.configureAccessPoint()
                GKLocalPlayer.local.register(self.challengeListener)   // challenge events
                if DebugHooks.dumpGameCenter { Task { await Self.dumpChallengeConfig() } }
                // Link the Game Center player into the shared portable profile now that
                // auth has completed (it's async — bootstrap may have run first).
                Task { await PlayerIdentityStore.shared.linkNativeIdentity() }
            }
        }
    }

    /// TIDBITS_GC_DUMP=1: print what Game Center hands this build, so a missing
    /// challenge can be told apart from a broken listener.
    private static func dumpChallengeConfig() async {
        do {
            let challenges = try await GKChallengeDefinition.all
            let activities = try await GKGameActivityDefinition.all
            print("[GameCenter] challenges: \(challenges.map { "\($0.identifier) state=\($0.releaseState.rawValue)" })")
            print("[GameCenter] durations: \(challenges.map { "\($0.identifier) \($0.durationOptions) repeatable=\($0.isRepeatable)" })")
            print("[GameCenter] activities: \(activities.map { "\($0.identifier) state=\($0.releaseState.rawValue)" })")
            // TIDBITS_GC_CHALLENGE=1: open the system's screen for creating one.
            #if !os(tvOS)
            if DebugHooks.openChallenge, let id = challenges.first?.identifier {
                await GKAccessPoint.shared.trigger(challengeDefinitionID: id)
            }
            #endif
        } catch {
            print("[GameCenter] config: \(error.localizedDescription)")
        }
    }

    // MARK: Access point + dashboard

    private func configureAccessPoint() {
        // Intentionally NEVER activate the floating access point (the "rocketship"
        // that otherwise sits on top of the app permanently). GameKit still shows
        // its own transient "Welcome back" sign-in banner off the authenticate
        // handler — that's a separate path. Game Center is reached on demand from
        // the Records screen (showDashboard()).
        GKAccessPoint.shared.isActive = false
    }

    /// Deliberately a no-op: we never show the floating access point. Kept so
    /// existing menu/gameplay callers compile; Game Center opens from Records.
    func setAccessPointActive(_ active: Bool) {
        GKAccessPoint.shared.isActive = false
    }

    /// Open the full Game Center dashboard (leaderboards + achievements + profile).
    func showDashboard() {
        guard isAuthenticated else { return }
        GKAccessPoint.shared.trigger(state: .dashboard) {}
    }

    // MARK: Leaderboards

    func submit(_ value: Int, to leaderboardID: String) {
        guard isAuthenticated else { return }
        Task {
            do {
                try await GKLeaderboard.submitScore(
                    value, context: 0, player: GKLocalPlayer.local,
                    leaderboardIDs: [leaderboardID])
            } catch {
                print("[GameCenter] submit failed: \(error.localizedDescription)")
            }
        }
    }

    // MARK: Achievements

    /// Report achievement progress (0…100). GameKit ignores a value lower than
    /// already-reached, so it's safe to report the current computed progress
    /// after every game.
    func report(_ identifier: String, percent: Double = 100) {
        guard isAuthenticated else { return }
        Task {
            let a = GKAchievement(identifier: identifier)
            a.percentComplete = max(0, min(100, percent))
            a.showsCompletionBanner = true
            do { try await GKAchievement.report([a]) }
            catch { print("[GameCenter] achievement \(identifier): \(error.localizedDescription)") }
        }
    }

    // MARK: Top view controller (for presenting GameKit UIKit screens)

    #if canImport(UIKit)
    static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .first { $0.activationState == .foregroundActive } as? UIWindowScene
        var vc = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }
    #endif
}

/// Receives "Play" from Game Center. tvOS leaves GKGameActivityListener out of
/// GKLocalPlayerListener, so both are declared; registration dispatches by selector.
/// The scores submitted after the game count toward the challenge on their own.
private final class ChallengeListener: NSObject, GKLocalPlayerListener, GKGameActivityListener {
    func player(_ player: GKPlayer, wantsToPlay activity: GKGameActivity,
                completionHandler: @escaping @Sendable (Bool) -> Void) {
        let isClassic = activity.activityDefinition.identifier == GameCenterManager.Activity.classic
        if isClassic {
            Task { @MainActor in GameCenterManager.shared.routeChallenge(.classic) }
        }
        completionHandler(isClassic)
    }
}
