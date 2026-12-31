#if SHOTS
import Foundation
import SwiftData
#if os(iOS)
import UIKit
#endif

/// The capture build (tools/shots.json): another app, `.shots` on its id, that holds no address of the real
/// server, keeps nothing between launches, and starts from invented records.
nonisolated enum ShotsEnv {
    /// Where a capture build sends what would have gone to a server: a port nothing listens on.
    static let nowhere = "http://127.0.0.1:9"

    private static var env: [String: String] { ProcessInfo.processInfo.environment }
    static var show: String? { env["APP_SHOW"] }
    static var sideways: Bool { env["APP_LANDSCAPE"] == "1" }
    static var now: Date { env["APP_NOW"].flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date() }

    @MainActor static func prepare(_ context: ModelContext) {
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        UserDefaults.standard.set(true, forKey: "tidbits.hasOnboarded")
        if let look = env["APP_APPEARANCE"] { UserDefaults.standard.set(look, forKey: Appearance.storageKey) }
        DebugHooks.seedRecordsIfRequested(context)
        ShotsData.seed(context)
        #if os(iOS)
        if sideways {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                }
            }
        }
        #endif
    }
}
#endif
