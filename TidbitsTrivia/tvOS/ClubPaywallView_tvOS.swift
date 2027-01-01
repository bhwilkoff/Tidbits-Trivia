#if os(tvOS)
import SwiftUI
import StoreKit

/// Apple TV Tidbits Club paywall — ten-foot, dark-first mirror of the iOS `ClubPaywallView`
/// (docs/CLUB-MONETIZATION-BUILD.md, MONETIZATION §4a). Reuses the SAME shared `StoreKitStore` /
/// `EntitlementStore`; only the presentation is tvOS-native — `TVTheme` dark palette,
/// focusable `TVChipStyle` plan buttons (never `.buttonStyle(.plain)`, which would kill
/// focusability), and `TVRecordsCard` for the panel chrome (shared with `RecordsView_tvOS`).
///
/// R-MON-2: purchase is via StoreKit only. There is no sign-in surface here (Settings owns
/// that) — the web note points back there, never a code/QR field.
struct ClubPaywallView_tvOS: View {
    /// Set when the paywall is shown INLINE (Settings swaps its own content rather than
    /// stacking a second `.fullScreenCover` — see `SettingsView_tvOS`). nil means "I'm a
    /// modal, dismiss me."
    var onClose: (() -> Void)? = nil

    @Environment(EntitlementStore.self) private var entitlement
    @Environment(\.dismiss) private var dismiss
    @State private var store = StoreKitStore.shared
    @State private var busy: String? = nil        // productID mid-purchase
    @State private var message: String? = nil
    @FocusState private var focus: PWFocus?

    private enum PWFocus: Hashable { case plan(Int), restore, retry }

    private let pillars = ClubFeature.allCases

    var body: some View {
        ZStack {
            TVTheme.bg.ignoresSafeArea()
            ScrollView {
                // Joining sits beside what Club adds, so both and Restore are on the first screen:
                // a television scrolls only to what can take focus, and text below the fold stays there.
                VStack(alignment: .leading, spacing: 24) {
                    hero
                    if entitlement.isClub { memberBanner } else {
                        HStack(alignment: .top, spacing: 40) {
                            pillarList.frame(maxWidth: .infinity)
                            VStack(alignment: .leading, spacing: 24) {
                                plans
                                if let message { status(message) }
                                legalFooter
                                webNote
                                restoreRow      // the rarest thing on the screen, so the lowest
                            }
                            .frame(width: 640, alignment: .leading)
                            .focusSection()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onExitCommand { if let onClose { onClose() } else { dismiss() } }   // Menu leaves the paywall
        .defaultFocus($focus, .plan(0))
        .task { await store.loadProducts() }
        // With no plans the default has no target, and nothing on the screen is lit. Try Again is
        // lit once it is in the tree, which is a beat after the store answers.
        .task(id: !store.loading && store.products.isEmpty) {
            guard !store.loading, store.products.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(500))
            focus = .retry
        }
    }

    private var hero: some View {
        TVRecordsCard(fill: Tidbits.Palette.blue, dark: false) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: "star.circle.fill").font(.system(size: 60, weight: .black)).foregroundStyle(.white)
                Text("Get better, not just play more")
                    .font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(.white)
                Text("A map of everything you know, a library of every fact you've learned, and new ways to test yourself.")
                    .font(.system(size: 27, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                Text("The whole game stays free. Club is the layer on top.")
                    .font(.system(size: 23, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.75))
            }
        }
    }

    private func status(_ message: String) -> some View {
        Text(message).font(.system(size: 25, weight: .medium, design: .rounded))
            .foregroundStyle(TVTheme.textSoft)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var memberBanner: some View {
        TVRecordsCard(dark: true) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 48, weight: .black)).foregroundStyle(Tidbits.Palette.mint)
                Text("You're a Club member").font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(TVTheme.text)
                Text("Thanks for backing Tidbits.").font(.system(size: 25, weight: .medium, design: .rounded)).foregroundStyle(TVTheme.textSoft)
            }
        }
    }

    private var pillarList: some View {
        TVRecordsCard(dark: true) {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(pillars) { pillar in
                    HStack(alignment: .top, spacing: 20) {
                        Image(systemName: pillar.symbol).font(.system(size: 30, weight: .bold)).foregroundStyle(Tidbits.Palette.blue).frame(width: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pillar.title).font(.system(size: 29, weight: .bold, design: .rounded)).foregroundStyle(TVTheme.text)
                            Text(pillar.blurb).font(.system(size: 24, weight: .medium, design: .rounded)).foregroundStyle(TVTheme.textSoft)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var plans: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.loading && store.products.isEmpty {
                ProgressView().tint(.white)
            } else if store.products.isEmpty {
                // A store that didn't answer is a RECOVERABLE state, never a dead end — the
                // retry button is what App Review 2.1(a) found missing behind the error text.
                Text(store.lastError
                     ?? (store.returnedEmpty
                         ? "The plans aren't available right now. Try again later."
                         : "The App Store didn't send the plans back. This usually clears on a second try."))
                    .font(.system(size: 25, weight: .medium, design: .rounded)).foregroundStyle(TVTheme.textSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try Again") { Task { await store.loadProducts() } }
                    .buttonStyle(TVChipStyle(accent: Tidbits.Palette.blue, selected: false))
                    .focused($focus, equals: .retry)
            } else {
                ForEach(Array(store.products.enumerated()), id: \.element.id) { i, product in
                    planButton(product, index: i)
                }
            }
        }
    }

    private func planButton(_ product: StoreKit.Product, index: Int) -> some View {
        let isLifetime = product.id == StoreKitStore.Product.lifetime.rawValue
        let isAnnual = product.id == StoreKitStore.Product.annual.rawValue
        let tag = isLifetime ? "Founding Member · limited time" : (isAnnual ? "Best value" : nil)
        return Button {
            Task { await buy(product) }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName).font(.system(size: 29, weight: .heavy, design: .rounded))
                    if let tag { Text(tag).font(.system(size: 23, weight: .semibold, design: .rounded)).opacity(0.85) }
                }
                Spacer()
                if busy == product.id { ProgressView().tint(.white) }
                else { Text(Self.priceLabel(product)).font(.system(size: 31, weight: .black, design: .rounded)) }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(TVChipStyle(accent: isLifetime ? Tidbits.Palette.coral : Tidbits.Palette.blue, selected: false))
        .focused($focus, equals: .plan(index))
        .disabled(busy != nil)
    }

    private var restoreRow: some View {
        Button("Restore Purchases") { Task { await store.restore(); message = entitlement.isClub ? nil : "No purchase found to restore." } }
            .buttonStyle(TVChipStyle(accent: Tidbits.Palette.blue, selected: false))
            .focused($focus, equals: .restore)
    }

    /// R-MON-2 — an existing membership unlocks by SIGNING IN (Settings → Profile), never a
    /// code field. Worded neutrally (no external-purchase steering) for App Store 3.1.3(b).
    private var webNote: some View {
        Text("Already have Tidbits Club? Sign in with the same account in Settings and it unlocks here.")
            .font(.system(size: 23, weight: .medium, design: .rounded)).foregroundStyle(TVTheme.textSoft)
    }

    /// App Store 3.1.2 — auto-renew disclosure must appear next to the purchase controls.
    /// tvOS has no browser, so Terms/Privacy are cited by URL (Apple's tvOS convention) rather
    /// than as tappable links.
    private var legalFooter: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(store.legalDisclosure)
                .font(.system(size: 23, weight: .medium, design: .rounded)).foregroundStyle(TVTheme.textSoft)
            Text("Terms of Use and Privacy Policy: tidbitstrivia.com/terms.html · tidbitstrivia.com/privacy.html")
                .font(.system(size: 23, weight: .semibold, design: .rounded)).foregroundStyle(TVTheme.textSoft)
        }
    }

    /// Price with billing period for subscriptions (e.g. "$29.99/yr"); the raw price for the
    /// one-time lifetime product. Apple requires the period be shown before purchase.
    static func priceLabel(_ product: StoreKit.Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else { return product.displayPrice }
        let unit: String
        switch period.unit {
        case .day: unit = "day"; case .week: unit = "wk"; case .month: unit = "mo"; case .year: unit = "yr"
        @unknown default: return product.displayPrice
        }
        return "\(product.displayPrice)/\(unit)"
    }

    private func buy(_ product: StoreKit.Product) async {
        busy = product.id; message = nil
        switch await store.purchase(product) {
        case .success:   message = nil
        case .pending:   message = "Your purchase is pending approval. Club unlocks once it's approved."
        case .cancelled: break
        case .failed:    message = store.lastError ?? "That didn't go through. No charge was made — try again."
        }
        busy = nil
    }
}
#endif
