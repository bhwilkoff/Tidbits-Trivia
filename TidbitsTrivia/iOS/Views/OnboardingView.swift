#if os(iOS)
import SwiftUI

/// First-run walkthrough — shown once. Frames the app around its mission:
/// play, learn, compete (in that order — learning is the point, not a
/// side effect). A HintBanner/Walkthrough per universal-feature-states.
struct OnboardingView: View {
    let onDone: () -> Void
    @State private var page = 0
    @State private var pageHeight: CGFloat = 0

    private struct Slide: Identifiable {
        let id = UUID(); let symbol: String; let pop: Pop; let title: String; let body: String
    }
    private let slides = [
        Slide(symbol: "globe.americas.fill", pop: .blue,
              title: "All of Wikipedia,\nas trivia", body: "Thousands of questions built from real Wikipedia facts — and you can spin up a quiz on any topic you like."),
        Slide(symbol: "lightbulb.fill", pop: .yellow,
              title: "Learn something\nevery round", body: "Miss one? We show you the fact and the article. Missed questions quietly come back so they actually stick."),
        Slide(symbol: "person.2.fill", pop: .grape,
              title: "Solo or\ntogether", body: "Chase your own best score, keep a daily streak, or pass the phone for 2–4 player trivia night."),
    ]

    // The system's page dots are white, which vanishes on the cream background.
    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
        UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(Tidbits.Palette.ink)
        UIPageControl.appearance().pageIndicatorTintColor = UIColor(Tidbits.Palette.ink).withAlphaComponent(0.25)
    }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(Array(slides.enumerated()), id: \.offset) { i, slide in
                    // §14.5: a slide scrolls when large text makes it taller than the page,
                    // and centres when it does not (the old Spacers clipped it instead).
                    ScrollView {
                    VStack(spacing: 22) {
                        Image(systemName: slide.symbol)
                            .scaledFont(72, weight: .black)
                            .glyphGrowthCap()
                            .accessibilityHidden(true)
                            .foregroundStyle(slide.pop.on)
                            .frame(width: 132, height: 132)
                            .background(Circle().fill(slide.pop.fill))
                            .overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 4))
                        Text(slide.title)
                            .scaledFont(32, weight: .black, design: .rounded)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .foregroundStyle(Tidbits.Palette.ink)
                        Text(slide.body)
                            .font(Tidbits.TypeRamp.l4)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Tidbits.Palette.inkSoft)
                            .padding(.horizontal, 28)
                    }
                    .padding(.bottom, 44)   // clear of the page dots
                    .frame(maxWidth: .infinity)
                    .centredInScroll(pageHeight)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .tag(i)
                }
            }
            .readsHeight($pageHeight)
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button(page == slides.count - 1 ? "Start Playing" : "Next") {
                if page < slides.count - 1 { withAnimation { page += 1 } } else { onDone() }
            }
            .buttonStyle(ChunkyButtonStyle())
            .padding(.horizontal, Tidbits.Metric.pad)
            .padding(.trailing, Tidbits.Metric.shadowOffset)
            .padding(.bottom, 24)

            if page < slides.count - 1 {
                Button { onDone() } label: { Text("Skip").expandedHitTarget() }
                    .tint(Tidbits.Palette.inkSoft).padding(.bottom, 8)
            }
        }
        .readableColumn(ReadableWidth.control)          // §13.6
        .background(Tidbits.Palette.bg.ignoresSafeArea())
    }
}
#endif
