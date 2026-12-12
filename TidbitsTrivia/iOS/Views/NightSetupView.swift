#if os(iOS)
import SwiftUI

/// Configure a Trivia Night before it starts — the "host picks the night" screen.
/// Start from a preset, then tune: which rounds (question types) are in play and
/// how many questions each, plus the category. Presets-first so the common path is
/// one tap (clarity over cleverness — the learning-orientation check); the per-round
/// controls are there when a host wants to curate. Returns the assembled `NightPlan`.
struct NightSetupView: View {
    let onStart: (NightPlan, TriviaCategory, NightStartMode) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var rounds: [NightRound] = NightPlan.pub.rounds
    @State private var category: TriviaCategory = .named("mixed")
    @State private var presetName: String = "Pub Night"
    @State private var startMode: NightStartMode = .solo
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var chipFloor: CGFloat = 150

    private var plan: NightPlan { NightPlan(rounds: rounds.filter { $0.count > 0 }) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    intro
                    modeSection
                    presetSection
                    roundsSection
                    categorySection
                }
                .padding(.horizontal, Tidbits.Metric.pad)
                .padding(.bottom, 120)
            }
            .background(Tidbits.Palette.bg.ignoresSafeArea())
            .navigationTitle("Trivia Night")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) { startBar }
        }
    }

    private var intro: some View {
        Text("A night of mixed rounds — every kind of question, one game. Every answer ends on a fact to learn.")
            .font(Tidbits.TypeRamp.l4).foregroundStyle(Tidbits.Palette.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    }

    // MARK: Play mode (solo vs host for others)

    private var modeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Who's playing").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            ReflowStack(spacing: 10) {
                modeChip(.solo, "Just this device", "person.fill", "Solo or pass-and-play")
                modeChip(.host, "Host for others", "dot.radiowaves.left.and.right", "Everyone joins on their own device")
            }
        }
    }

    private func modeChip(_ mode: NightStartMode, _ title: String, _ symbol: String, _ blurb: String) -> some View {
        let on = startMode == mode
        return Button { startMode = mode } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: symbol).scaledFont(18, weight: .black)
                    .foregroundStyle(on ? Tidbits.Palette.coral.legibleForeground : Tidbits.Palette.ink)
                Text(title).font(Tidbits.TypeRamp.l3).foregroundStyle(on ? Tidbits.Palette.coral.legibleForeground : Tidbits.Palette.ink)
                Text(blurb).font(Tidbits.TypeRamp.l5)
                    .foregroundStyle((on ? Tidbits.Palette.coral.legibleForeground : Tidbits.Palette.inkSoft).opacity(0.85))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .padding(14)
            .chunkyCard(fill: on ? Tidbits.Palette.coral : Tidbits.Palette.surface)
            .padding(.trailing, Tidbits.Metric.shadowOffset)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Presets

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Start from").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            ForEach(NightPlan.presets, id: \.name) { preset in
                Button {
                    rounds = preset.plan.rounds
                    presetName = preset.name
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Text(preset.name).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                            Spacer()
                            Image(systemName: presetName == preset.name ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(presetName == preset.name ? Tidbits.Palette.coral : Tidbits.Palette.inkSoft)
                        }
                        // The full lineup — owner: it must be OBVIOUS what the
                        // rounds are and how many questions each holds.
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(preset.plan.rounds.enumerated()), id: \.offset) { i, round in
                                HStack(spacing: 6) {
                                    Text("\(i + 1).").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                                        .frame(minWidth: 18, alignment: .trailing)
                                    Image(systemName: round.kind.symbol).scaledFont(11, weight: .bold)
                                        .foregroundStyle(round.kind.accent)
                                    Text(round.kind.nightRoundTitle).font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.ink)
                                    Text("· \(round.count) questions").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .chunkyCard(fill: presetName == preset.name ? Tidbits.Palette.coral.opacity(0.16) : Tidbits.Palette.surface)
                    .padding(.trailing, Tidbits.Metric.shadowOffset)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(presetName == preset.name ? .isSelected : [])
            }
        }
    }

    // MARK: Rounds (add/remove types, tune counts)

    private var roundsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Rounds").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
                Spacer()
                Text("\(plan.totalQuestions) questions").font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
            }
            ForEach(NightPlan.allKinds, id: \.self) { kind in
                roundRow(kind)
            }
        }
    }

    private func roundRow(_ kind: GameMode) -> some View {
        let count = rounds.first(where: { $0.kind == kind })?.count ?? 0
        let on = count > 0
        return HStack(spacing: 12) {
            Image(systemName: kind.symbol)
                .scaledFont(15, weight: .black)
                .foregroundStyle(on ? kind.accent.legibleForeground : Tidbits.Palette.inkSoft)
                .frame(width: 38, height: 38)
                .background(Circle().fill(on ? kind.accent : Tidbits.Palette.surface))
                .overlay(Circle().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                .glyphGrowthCap()
            // §14.4: the stepper drops under the round's name at the accessibility sizes.
            ReflowStack(spacing: 8, columnAt: .accessibility1) {
            VStack(alignment: .leading, spacing: 1) {
                Text(kind.nightRoundTitle).font(Tidbits.TypeRamp.l3).foregroundStyle(Tidbits.Palette.ink)
                Text(kind.blurb).font(Tidbits.TypeRamp.l5).foregroundStyle(Tidbits.Palette.inkSoft)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Stepper(value: Binding(
                get: { count },
                set: { setCount($0, for: kind) }), in: 0...10) {
                Text(on ? "\(count)" : "—")
                    .scaledFont(17, weight: .black, design: .rounded, monospacedDigit: true)
                    .foregroundStyle(on ? Tidbits.Palette.ink : Tidbits.Palette.inkSoft)
                    .frame(width: 28)
            }
            .labelsHidden()
            .fixedSize()
            .accessibilityLabel("\(kind.nightRoundTitle) questions")
            .accessibilityValue(on ? "\(count)" : "None")
            }
        }
        .padding(12)
        .chunkyCard(fill: Tidbits.Palette.surface)
        .padding(.trailing, Tidbits.Metric.shadowOffset)
    }

    private func setCount(_ newCount: Int, for kind: GameMode) {
        presetName = ""   // a manual edit means we're off-preset
        if let i = rounds.firstIndex(where: { $0.kind == kind }) {
            if newCount <= 0 { rounds.remove(at: i) }
            else { rounds[i].count = newCount }
        } else if newCount > 0 {
            // Insert in the canonical running order.
            let order = NightPlan.allKinds
            let newRound = NightRound(kind: kind, count: newCount)
            let insertAt = rounds.firstIndex { (order.firstIndex(of: $0.kind) ?? 0) > (order.firstIndex(of: kind) ?? 0) } ?? rounds.count
            rounds.insert(newRound, at: insertAt)
        }
    }

    // MARK: Category

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Category").font(Tidbits.TypeRamp.l2).foregroundStyle(Tidbits.Palette.ink)
            // Wrapped grid, never a horizontal rail (Decision 036 native-first).
            LazyVGrid(columns: [GridItem(.adaptive(minimum: min(chipFloor, 300)), spacing: 10)], alignment: .leading, spacing: 10) {
                ForEach(TriviaCategory.all) { cat in
                    let on = category.id == cat.id
                    Button { category = cat } label: {
                        Text(cat.name).font(Tidbits.TypeRamp.l3)
                            .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.8)
                            .foregroundStyle(on ? cat.color.legibleForeground : Tidbits.Palette.ink)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 12).padding(.vertical, 11)
                            .background(Capsule().fill(on ? cat.color : Tidbits.Palette.surface))
                            .overlay(Capsule().strokeBorder(Tidbits.Palette.border, lineWidth: 2.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private var startBar: some View {
        Button {
            let p = plan
            guard !p.rounds.isEmpty else { return }
            dismiss()
            onStart(p, category, startMode)
        } label: {
            Text(plan.rounds.isEmpty ? "Add a round to start"
                 : (startMode == .host ? "Open the Room · \(plan.totalQuestions) Qs"
                                       : "Start the Night · \(plan.totalQuestions) Qs"))
        }
        .buttonStyle(ChunkyButtonStyle(fill: Tidbits.Palette.coral, textColor: Tidbits.Palette.coral.legibleForeground))
        .disabled(plan.rounds.isEmpty)
        .padding(.horizontal, Tidbits.Metric.pad)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }
}
#endif
