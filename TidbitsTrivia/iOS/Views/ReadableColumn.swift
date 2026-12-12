#if os(iOS)
import SwiftUI

/// iOS-DESIGN §2.2a — cap scrolling content at a readable measure.
///
/// iPhone-first horizontal padding is correct at 390pt and wrong at 1032pt: on an iPad Pro
/// it stretched the option buttons edge to edge with their text stranded at the far left,
/// and left most of the display empty. 760pt keeps a tap target a sensible size and a line
/// of prose a readable measure, while staying a no-op on every iPhone width.
///
/// Alignment matters more than it looks. A surface with a system `navigationTitle` renders
/// that title flush-left in the nav bar, which no content modifier can move — centring the
/// column underneath it leaves the title visibly orphaned. Those surfaces pass `.leading`
/// so the column lines up with their title; surfaces that own their heading (the game, Home)
/// centre.
struct ReadableColumn: ViewModifier {
    var maxWidth: CGFloat = ReadableWidth.column
    var alignment: Alignment = .center

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth, alignment: alignment)
            .frame(maxWidth: .infinity, alignment: alignment)
    }
}

extension View {
    /// Cap this content at a readable width (§2.2a). Pass `.leading` under a system
    /// navigation title so the column aligns with it.
    func readableColumn(_ maxWidth: CGFloat = ReadableWidth.column, alignment: Alignment = .center) -> some View {
        modifier(ReadableColumn(maxWidth: maxWidth, alignment: alignment))
    }
}

extension View {
    /// The page margin (iOS-DESIGN §13.2): 16pt on a phone, 24pt at regular width, from
    /// the safe area, so content keeps clear of the open iPhone Duo's side strip and of
    /// the display's edge alike. A value change, never a new view, when the Duo folds.
    func pagePadding() -> some View { modifier(PagePadding()) }
}

private struct PagePadding: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        content.padding(.horizontal, hSize == .regular ? 24 : Tidbits.Metric.pad)
    }
}

/// The widths the regular-width rules share (iOS-DESIGN §2.2a, §13).
enum ReadableWidth {
    /// One column of reading or tapping.
    static let column: CGFloat = 760
    /// Two columns side by side; each keeps roughly a phone's measure.
    static let twoColumns: CGFloat = 1040
    /// Below this measured width a screen stays one column (the open iPhone Duo in
    /// portrait is 669pt; in landscape, beside the system strip, 867pt).
    static let twoColumnFloor: CGFloat = 700
    /// A screen that is one centred form or one decision.
    static let control: CGFloat = 520

    /// §13.1 + §14.5: two columns need regular width, the measured room, AND a text size
    /// that leaves each column a usable measure. At the accessibility sizes a half-width
    /// column holds three words a line, so the screen reads as one column instead.
    static func allowsTwoColumns(hSize: UserInterfaceSizeClass?, width: CGFloat,
                                 typeSize: DynamicTypeSize) -> Bool {
        hSize == .regular && width >= twoColumnFloor && !typeSize.isAccessibilitySize
    }
}

// MARK: - Two columns at regular width (iOS-DESIGN §13.4)

nonisolated private struct SecondColumnKey: LayoutValueKey {
    static let defaultValue = false
}

extension View {
    /// At two columns this child stands in the second column. Declaration order is
    /// still the one-column order, so a screen reads the same on a phone.
    func secondColumn(_ isSecond: Bool = true) -> some View {
        layoutValue(key: SecondColumnKey.self, value: isSecond)
    }
}

/// One layout for one column AND two, so a fold or a window resize moves the same views
/// instead of building new ones: a typed answer, a focused field and a scroll offset all
/// survive the change (iOS-DESIGN §13.3). Switching between a VStack and an HStack would
/// rebuild every child.
struct ColumnsLayout: Layout {
    var twoColumns: Bool
    var spacing: CGFloat
    var alignment: HorizontalAlignment = .center
    var gutter: CGFloat = 20
    /// The fold, in this layout's own coordinates, while the display is partly folded.
    var fold: ClosedRange<CGFloat>? = nil

    /// The two columns' horizontal extents for a width: halves either side of a gutter,
    /// or, while folded, either side of the fold, so neither column bends across it.
    static func columns(width: CGFloat, gutter: CGFloat,
                        fold: ClosedRange<CGFloat>?) -> (first: ClosedRange<CGFloat>, second: ClosedRange<CGFloat>) {
        if let fold, fold.lowerBound > width * 0.3, fold.upperBound < width * 0.7 {
            return (0...fold.lowerBound, fold.upperBound...width)
        }
        let half = max(0, (width - gutter) / 2)
        return (0...half, (half + gutter)...max(half + gutter, width))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        guard twoColumns else {
            return CGSize(width: width, height: stackHeight(Array(subviews), width: width))
        }
        let cols = Self.columns(width: width, gutter: gutter, fold: fold)
        let first = subviews.filter { !$0[SecondColumnKey.self] }
        let second = subviews.filter { $0[SecondColumnKey.self] }
        return CGSize(width: width,
                      height: max(stackHeight(first, width: span(cols.first)),
                                  stackHeight(second, width: span(cols.second))))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard twoColumns else {
            stack(Array(subviews), x: bounds.minX, width: bounds.width, top: bounds.minY)
            return
        }
        let cols = Self.columns(width: bounds.width, gutter: gutter, fold: fold)
        stack(subviews.filter { !$0[SecondColumnKey.self] },
              x: bounds.minX + cols.first.lowerBound, width: span(cols.first), top: bounds.minY)
        stack(subviews.filter { $0[SecondColumnKey.self] },
              x: bounds.minX + cols.second.lowerBound, width: span(cols.second), top: bounds.minY)
    }

    private func span(_ r: ClosedRange<CGFloat>) -> CGFloat { r.upperBound - r.lowerBound }

    private func stackHeight(_ views: [LayoutSubview], width: CGFloat) -> CGFloat {
        var total: CGFloat = 0
        var placed = 0
        for v in views {
            let h = v.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            guard h > 0 else { continue }
            total += h + (placed > 0 ? spacing : 0)
            placed += 1
        }
        return total
    }

    private func stack(_ views: [LayoutSubview], x: CGFloat, width: CGFloat, top: CGFloat) {
        var y = top
        var placed = 0
        for v in views {
            let size = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if size.height > 0, placed > 0 { y += spacing }
            let dx: CGFloat
            switch alignment {
            case .leading: dx = 0
            case .trailing: dx = width - size.width
            default: dx = (width - size.width) / 2
            }
            v.place(at: CGPoint(x: x + max(0, dx), y: y), anchor: .topLeading,
                    proposal: ProposedViewSize(width: width, height: size.height))
            if size.height > 0 { y += size.height; placed += 1 }
        }
    }
}

/// Where the fold runs, from Apple's reserved-region API (iOS 27.1), in the measured
/// view's own coordinates. Only a fold running top to bottom matters to side-by-side
/// columns; it is reported only while the display is partly folded.
nonisolated struct FoldBand: Equatable, Sendable {
    var range: ClosedRange<CGFloat>?

    init(_ proxy: GeometryProxy) {
        if #available(iOS 27.1, *) {
            for region in proxy.reservedRegions(kind: .division) where region.isActive {
                let f = region.frame
                if f.height >= f.width { range = f.minX...f.maxX }
            }
        }
    }
}

extension View {
    /// Reports where the fold crosses this view (nil when flat, closed, or on any other device).
    func readsFold(_ fold: Binding<ClosedRange<CGFloat>?>) -> some View {
        onGeometryChange(for: FoldBand.self) { FoldBand($0) } action: { fold.wrappedValue = $0.range }
    }
}

/// Two columns when the screen has the room (regular width AND at least
/// `ReadableWidth.twoColumnFloor` measured), one column otherwise — keyed on the size
/// class and the measured width, never the device or its orientation (§13.1).
struct AdaptiveColumns<Content: View>: View {
    var spacing: CGFloat
    var alignment: HorizontalAlignment = .center
    /// A screen with nothing for the second column stays one column.
    var enabled = true
    @ViewBuilder var content: Content

    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0
    @State private var fold: ClosedRange<CGFloat>?

    var body: some View {
        let two = enabled && ReadableWidth.allowsTwoColumns(hSize: hSize, width: width, typeSize: typeSize)
        ColumnsLayout(twoColumns: two, spacing: spacing, alignment: alignment, fold: two ? fold : nil) {
            content
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .readsFold($fold)
    }
}

// MARK: - A message with its actions pinned below (iOS-DESIGN §14.5)

/// The "Spacer, message, Spacer, buttons" screen (a hand-off, a turn's score, a shared
/// quiz) rebuilt so it survives large text: the message centres in a scroll view that
/// scrolls once it is taller than the window, and the actions stay pinned beneath it.
/// The Spacer version clipped the message (and could push the buttons off screen) at
/// the accessibility sizes.
struct PinnedActionPage<Content: View, Actions: View>: View {
    var spacing: CGFloat = 20
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(spacing: spacing) { content }
                .frame(maxWidth: .infinity)
                .centredInScroll(height)
        }
        .scrollBounceBehavior(.basedOnSize)
        .readsHeight($height)
        .safeAreaInset(edge: .bottom, spacing: spacing) {
            VStack(spacing: 12) { actions }
        }
    }
}

// MARK: - Rows that reflow at large text sizes (iOS-DESIGN §14.4)

/// A row of peers (two buttons, a pair of tiles, a strip of stats) that becomes a
/// column once the reader's text size is too large for them to share a line. ONE
/// `AnyLayout` whose kind changes, never `if large { VStack } else { HStack }`, so the
/// children keep their identity and state when the text size changes (§13.3).
/// To push a trailing child to the edge in the row, give the leading child
/// `.frame(maxWidth: .infinity, alignment: .leading)`; never a `Spacer`, which in the
/// column squeezed the text above it to one truncated line.
struct ReflowStack<Content: View>: View {
    var spacing: CGFloat = 14
    /// The text size at which the row becomes a column.
    var columnAt: DynamicTypeSize = .accessibility1
    var rowAlignment: VerticalAlignment = .center
    var columnAlignment: HorizontalAlignment = .leading
    @ViewBuilder var content: Content

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize >= columnAt
            ? AnyLayout(VStackLayout(alignment: columnAlignment, spacing: spacing))
            : AnyLayout(HStackLayout(alignment: rowAlignment, spacing: spacing))
        layout { content }
    }
}

extension View {
    /// Content at least as tall as its scroll view and centred in it, so a short form sits
    /// mid-window, while a taller one (a keyboard up, a short window) still scrolls. A
    /// fixed `containerRelativeFrame` height clipped whatever did not fit.
    func centredInScroll(_ height: CGFloat) -> some View {
        frame(minHeight: max(0, height), alignment: .center)
    }

    /// Reports the height this view was given (for `centredInScroll`).
    func readsHeight(_ height: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height.wrappedValue = $0 }
    }
}
#endif
