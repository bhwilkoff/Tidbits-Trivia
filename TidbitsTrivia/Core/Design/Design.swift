import SwiftUI

/// Tidbits design system — one intentional, playful, 90s-Memphis-inspired
/// language shared by every Apple surface. Web/Android keep token-parity
/// copies (see DESIGN tokens table in CLAUDE.md). Density comes from
/// removing chrome; pops of color come from a FIXED palette, never ad hoc.
enum Tidbits {

    // MARK: - Palette
    //
    // Warm-paper background + bold ink + a fixed set of "pop" colors.
    // Category accents are drawn ONLY from `pops` so the app never
    // invents a seventh hue.
    //
    // Every neutral is a light/dark PAIR (docs/DARK-MODE-DESIGN.md §4, Direction A
    // "Die-cut"): in dark the sticker edge flips to cream, the offset slab stays
    // near-black, and surfaces get LIGHTER as they rise (bgDeep < bg < surface <
    // surfaceRaised). The pop FILLS are the same in both modes (P5); what changes
    // is the text on them (`Pop.on`) and the text OF them (`Pop.text`). This file
    // is the only place a hex may appear.

    enum Palette {
        static let bg            = Color.tidbits(light: 0xFBF3E4, dark: 0x2A2521) // warm cream "paper" / warm charcoal
        static let bgDeep        = Color.tidbits(light: 0xF3E7CE, dark: 0x1E1A17) // recessed plate: reveal, track, picture
        static let surface       = Color.tidbits(light: 0xFFFFFF, dark: 0x3A342E) // card / option / chip fill
        static let surfaceRaised = Color.tidbits(light: 0xFFFFFF, dark: 0x453E37) // sheets, dialogs, popovers
        static let ink           = Color.tidbits(light: 0x1A1714, dark: 0xF7EFE2) // primary text, icons
        static let inkSoft       = Color.tidbits(light: 0x6B6157, dark: 0xC8BDAE,
                                                 lightHC: 0x4F463E, darkHC: 0xE0D6C8) // secondary text
        static let border        = Color.tidbits(light: 0x1A1714, dark: 0xE6DCCB,
                                                 darkHC: 0xFFF7EA)                   // the sticker edge (die-cut in dark)
        static let shadow        = Color.tidbits(light: 0x1A1714, dark: 0x080706) // the hard offset slab: stays dark
        /// Slab under an ink-filled button: a black slab under a black button merges into one lump, so light mode uses warm grey.
        static let inkSlab       = Color.tidbits(light: 0x6B6157, dark: 0x080706)
        /// Text on an INK-filled control (Next, a toast): white in light, ink in dark,
        /// where the ink fill itself has turned cream.
        static let onInk         = Color.tidbits(light: 0xFFFFFF, dark: 0x1A1714)
        /// The app tint (AccentColor pair): blue in light, the lighter blueText in dark.
        static let accent        = Color.tidbits(light: 0x2D5BFF, dark: 0x93AAFF)
        /// The fill of a chosen-and-wrong answer in a live room (was a hard-coded pale pink).
        static let wrongTint     = Color.tidbits(light: 0xF3D1CD, dark: 0x6B3E39)
        /// Ink that does NOT flip: text on a light pop fill, and on the always-light
        /// artefacts (QR plate, share images). Never use it on a themed surface.
        static let inkFixed      = Color(hex: 0x1A1714)
        #if os(iOS)
        /// A native grouped Form/List in a sheet: the system greys in light (unchanged),
        /// the warm charcoal canvas with `surfaceRaised` rows in dark, so a dark
        /// Settings sheet is not the cool system grey beside our warm cards.
        static let groupedBg  = Color(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark
            ? UIColor(tidbitsHex: 0x2A2521) : UIColor.systemGroupedBackground.resolvedColor(with: $0) })
        static let groupedRow = Color(uiColor: UIColor { @Sendable in $0.userInterfaceStyle == .dark
            ? UIColor(tidbitsHex: 0x453E37) : UIColor.secondarySystemGroupedBackground.resolvedColor(with: $0) })
        #endif
        /// The QR plate: white in every mode, so the code stays dark-on-light (§6).
        static let qrPlate       = Color.white

        // The pops — playful primaries + Memphis accents. Same fill in both modes.
        static let coral    = Pop.coral.fill   // primary CTA
        static let blue     = Pop.blue.fill    // interactive / links
        static let yellow   = Pop.yellow.fill  // highlight / streak
        static let mint     = Pop.mint.fill    // correct / go
        static let grape    = Pop.grape.fill   // category accent (#7C4DEF so white text passes, D4)
        static let pink     = Pop.pink.fill    // category accent
        static let teal     = Pop.teal.fill    // sweep mode accent

        // A pop used as TEXT or a small glyph on surface/bg (D4: every pop-as-text
        // passes 4.5:1 in both modes).
        static let coralText  = Pop.coral.text
        static let blueText   = Pop.blue.text
        static let yellowText = Pop.yellow.text
        static let mintText   = Pop.mint.text
        static let grapeText  = Pop.grape.text
        static let pinkText   = Pop.pink.text
        static let tealText   = Pop.teal.text

        static let correct  = mint
        static let wrong    = coral

        /// The rotation used to color categories deterministically.
        static let popOrder: [Pop] = [.coral, .blue, .yellow, .mint, .grape, .pink]
        static let pops: [Color] = popOrder.map(\.fill)
        static func pop(at index: Int) -> Pop { popOrder[((index % popOrder.count) + popOrder.count) % popOrder.count] }
    }

    // MARK: - Typography
    //
    // Six levels, SF Rounded (native, playful, ten-foot legible on tvOS).
    // Refuse a seventh — refactor instead (mobile-first-density-design).

    //
    // iOS-DESIGN §14.1: on iOS every level is a system TEXT STYLE, so it follows
    // Dynamic Type; at the default size each is within a point of the old fixed
    // value (L3 is headline, 17 for 18). macOS and tvOS keep the fixed sizes they
    // were designed at: the Mac's text styles are smaller (body is 13) and tvOS
    // has no Dynamic Type.
    enum TypeRamp {
        #if os(iOS)
        static let l1 = Font.system(.largeTitle,  design: .rounded, weight: .black)    // page title
        static let l2 = Font.system(.title2,      design: .rounded, weight: .heavy)    // section
        static let l3 = Font.system(.headline,    design: .rounded, weight: .bold)     // emphasized body
        static let l4 = Font.system(.body,        design: .rounded, weight: .medium)   // body
        static let l5 = Font.system(.footnote,    design: .rounded, weight: .semibold) // caption
        static let l6 = Font.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit() // tabular
        #else
        static let l1 = Font.system(size: 34, weight: .black,    design: .rounded) // page title
        static let l2 = Font.system(size: 22, weight: .heavy,    design: .rounded) // section
        static let l3 = Font.system(size: 18, weight: .bold,     design: .rounded) // emphasized body
        static let l4 = Font.system(size: 17, weight: .medium,   design: .rounded) // body
        static let l5 = Font.system(size: 13, weight: .semibold, design: .rounded) // caption
        static let l6 = Font.system(size: 15, weight: .bold,      design: .rounded).monospacedDigit() // tabular
        #endif

        /// The text style a fixed display size grows with (§14.2): the nearest one at
        /// the default size, so a 30pt score grows like a large title and an 11pt
        /// eyebrow like a caption.
        static func textStyle(near size: CGFloat) -> Font.TextStyle {
            switch size {
            case 30...: return .largeTitle
            case 25..<30: return .title
            case 21..<25: return .title2
            case 19..<21: return .title3
            case 17..<19: return .body
            case 16..<17: return .callout
            case 15..<16: return .subheadline
            case 13..<15: return .footnote
            case 12..<13: return .caption
            default: return .caption2
            }
        }
    }

    // MARK: - Metrics
    enum Metric {
        static let radius: CGFloat = 18
        static let borderWidth: CGFloat = 3
        static let shadowOffset: CGFloat = 5   // hard "sticker" offset
        static let pad: CGFloat = 16
    }
}

// MARK: - Display sizes that follow Dynamic Type (iOS-DESIGN §14.2)
//
// A deliberate display size (a hero score, a room code, an icon sized to its
// card) is not a ramp level, but on iOS it still has to grow with the reader's
// text size. A `Font` cannot read the environment, so the scaling lives in one
// modifier: `@ScaledMetric` honours Dynamic Type AND any `.dynamicTypeSize(...)`
// cap above it. macOS and tvOS get the fixed size, unchanged.

struct ScaledSystemFont: ViewModifier {
    #if os(iOS)
    @ScaledMetric private var size: CGFloat
    #else
    private let size: CGFloat
    #endif
    let weight: Font.Weight
    let design: Font.Design
    let monospacedDigit: Bool

    init(size: CGFloat, weight: Font.Weight, design: Font.Design, relativeTo: Font.TextStyle?,
         monospacedDigit: Bool = false) {
        #if os(iOS)
        _size = ScaledMetric(wrappedValue: size, relativeTo: relativeTo ?? Tidbits.TypeRamp.textStyle(near: size))
        #else
        self.size = size
        #endif
        self.weight = weight
        self.design = design
        self.monospacedDigit = monospacedDigit
    }

    func body(content: Content) -> some View {
        let font = Font.system(size: size, weight: weight, design: design)
        content.font(monospacedDigit ? font.monospacedDigit() : font)
    }
}

extension View {
    /// A fixed display size that scales with Dynamic Type on iOS (§14.2). Use the
    /// ramp (`Tidbits.TypeRamp`) for everything that is not a display size.
    func scaledFont(_ size: CGFloat, weight: Font.Weight = .regular,
                    design: Font.Design = .default, relativeTo: Font.TextStyle? = nil,
                    monospacedDigit: Bool = false) -> some View {
        modifier(ScaledSystemFont(size: size, weight: weight, design: design, relativeTo: relativeTo,
                                  monospacedDigit: monospacedDigit))
    }
}

extension View {
    /// A decorative glyph beside text (a card's leading icon, a disclosure chevron)
    /// grows with the text up to XXXL and then stops (§14.3): past that, every point it
    /// takes is a point the words beside it need. Text is never capped this way.
    func glyphGrowthCap() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// Grows the TAPPABLE area of a small button label without moving anything
    /// (§14.6): the hit shape is padded out, then the layout padding is taken back.
    /// Apply it inside a `Button`'s label, never to the `Button` itself.
    func expandedHitTarget(horizontal: CGFloat = 8, vertical: CGFloat = 12) -> some View {
        padding(.horizontal, horizontal).padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.horizontal, -horizontal).padding(.vertical, -vertical)
    }
}

// MARK: - Pops (fill, the text on it, the text of it)
//
// Replaces the old `Color.legibleForeground` / `legibleAccent`, which decided by
// comparing colours for EQUALITY (`self == Palette.yellow`). That comparison is
// not reliable once palette entries are dynamic, and when it fell through it
// fell through silently to white-on-yellow. An enum cannot fall through: every
// call site names the pop, and the compiler checks the switch.

enum Pop: CaseIterable, Sendable {
    case coral, blue, yellow, mint, grape, pink, teal

    /// The fill. Identical in light and dark (DARK-MODE-DESIGN P5).
    var fill: Color {
        switch self {
        case .coral:  Color(hex: 0xFF5C5C)
        case .blue:   Color(hex: 0x2D5BFF)
        case .yellow: Color(hex: 0xFFC93C)
        case .mint:   Color(hex: 0x2FCB8A)
        case .grape:  Color(hex: 0x7C4DEF)
        case .pink:   Color(hex: 0xFF5DA2)
        case .teal:   Color(hex: 0x13B6C9)
        }
    }

    /// Text or an icon ON this fill, below hero-title size. Ink on the five light
    /// pops (white on coral was 3.03:1, on teal 2.45:1), white on blue and grape.
    var on: Color {
        switch self {
        case .blue, .grape: .white
        case .coral, .yellow, .mint, .pink, .teal: Tidbits.Palette.inkFixed
        }
    }

    /// `on` for a fill passed around as a plain Color; white for anything that is not a pop.
    static func on(fill: Color) -> Color { allCases.first { $0.fill == fill }?.on ?? .white }

    /// A HERO TITLE (28pt+ heavy, the large-text 3:1 rule) on this fill. White stays
    /// on coral and grape, where it passes (D4), in BOTH modes: a coral card is a light
    /// island (its content resolves light tokens), and a pop keeps one look (P5).
    /// Elsewhere it is `on`.
    var onTitle: Color {
        switch self {
        case .coral, .blue, .grape: .white
        case .yellow, .mint, .pink, .teal: Tidbits.Palette.inkFixed
        }
    }

    /// This pop used as TEXT (a category label, a "correct" line) on surface or bg.
    var text: Color {
        switch self {
        case .coral:  Color.tidbits(light: 0xC42B2B, dark: 0xFF8A85)
        case .blue:   Color.tidbits(light: 0x2049E8, dark: 0x93AAFF)
        case .yellow: Color.tidbits(light: 0x1A1714, dark: 0xFFD266)
        case .mint:   Color.tidbits(light: 0x187049, dark: 0x5FDDA6)
        case .grape:  Color.tidbits(light: 0x6B3FE0, dark: 0xBBA1FF)
        case .pink:   Color.tidbits(light: 0xC41A63, dark: 0xFF8FBF)
        case .teal:   Color.tidbits(light: 0x0B7380, dark: 0x4FD3E2)
        }
    }
}

// MARK: - Appearance (DARK-MODE-DESIGN §7, D2)
//
// One Settings row, System / Light / Dark, default System, on every platform but
// tvOS (always dark). Stored under "tidbits.appearance" so a launch argument
// (`-tidbits.appearance dark`) forces it for testing.

enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark
    static let storageKey = "tidbits.appearance"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "System"
        case .light:  "Light"
        case .dark:   "Dark"
        }
    }
    /// nil = follow the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light:  .light
        case .dark:   .dark
        }
    }
}

// MARK: - Hex + light/dark init

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue:  Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// A light/dark token pair, resolved by the view's appearance. `lightHC`/`darkHC`
    /// are the Increase Contrast values (§9). tvOS keeps the light value: the TV
    /// draws its own dark `TVTheme` and uses the palette only on its light cards.
    static func tidbits(light: UInt32, dark: UInt32, lightHC: UInt32? = nil, darkHC: UInt32? = nil) -> Color {
        #if os(iOS)
        // SwiftUI resolves colors on its async render thread too; a main-actor
        // closure traps there (crashed on an iPhone 12 at a results screen).
        return Color(uiColor: UIColor { @Sendable traits in
            let isDark = traits.userInterfaceStyle == .dark
            let high = traits.accessibilityContrast == .high
            let hex = isDark ? (high ? darkHC ?? dark : dark) : (high ? lightHC ?? light : light)
            return UIColor(tidbitsHex: hex)
        })
        #elseif os(macOS)
        return Color(nsColor: NSColor(name: nil) { @Sendable appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua,
                                                    .accessibilityHighContrastAqua,
                                                    .accessibilityHighContrastDarkAqua])
            let hex: UInt32
            switch match {
            case .darkAqua?: hex = dark
            case .accessibilityHighContrastDarkAqua?: hex = darkHC ?? dark
            case .accessibilityHighContrastAqua?: hex = lightHC ?? light
            default: hex = light
            }
            return NSColor(tidbitsHex: hex)
        })
        #else
        return Color(hex: light)
        #endif
    }
}

#if os(iOS)
extension UIColor {
    nonisolated convenience init(tidbitsHex hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#elseif os(macOS)
extension NSColor {
    nonisolated convenience init(tidbitsHex hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}
#endif

// MARK: - Chunky card (hard offset shadow + thick ink border)
//
// The signature sticker-book surface. Custom by necessity — no native
// modifier produces the hard-offset 90s look — but it's one reusable
// modifier, not scattered styling (native-platform-first: exhaust then
// encapsulate).

struct ChunkyCard: ViewModifier {
    var fill: Color = Tidbits.Palette.surface
    var radius: CGFloat = Tidbits.Metric.radius
    @Environment(\.self) private var environment
    func body(content: Content) -> some View {
        content
            .lightIsland(fill.isLightOpaqueFill(in: environment), current: environment.colorScheme)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            // Opaque base UNDER the fill: a tile may be tinted with a
            // translucent fill (e.g. category.color.opacity(0.18)); without an
            // opaque layer here, the near-black offset "shadow" rectangle below
            // bleeds straight through the tint and the whole tile reads dark
            // (dark-text-on-dark). Cream base = the tint composites over paper,
            // exactly as intended, and the shadow stays hidden except its slice.
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Tidbits.Palette.bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Tidbits.Palette.border, lineWidth: Tidbits.Metric.borderWidth)
            )
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Tidbits.Palette.shadow)
                    .offset(x: Tidbits.Metric.shadowOffset, y: Tidbits.Metric.shadowOffset)
            )
            // The hard offset shadow draws 5pt below the card's bounds. The
            // modifier reserves that vertical gutter itself so stacked cards
            // never collide (iOS-DESIGN §7.1). Call sites still reserve the
            // TRAILING gutter (the horizontal-grid-safe fold-in is a follow-up).
            .padding(.bottom, Tidbits.Metric.shadowOffset)
    }
}

// MARK: - Light islands (DARK-MODE-DESIGN §4, "a light pop is a light island")
//
// A card filled with one of the five LIGHT pops (coral, yellow, mint, pink, teal)
// keeps ink content in dark mode, exactly as in light: cream text on yellow is
// 1.2:1. Rather than hope every `Palette.ink` inside such a card was remembered,
// the card resolves its content in LIGHT tokens. The test is the fill's measured
// luminance, not an equality check against a palette entry, so it cannot fall
// through on a dynamic colour; translucent tints (pop.opacity(0.18)) and every
// themed surface measure dark in dark mode and are left alone.

extension Color {
    func isLightOpaqueFill(in environment: EnvironmentValues) -> Bool {
        let r = resolve(in: environment)
        guard r.opacity > 0.95 else { return false }
        func lin(_ c: Float) -> Float { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let l = 0.2126 * lin(r.red) + 0.7152 * lin(r.green) + 0.0722 * lin(r.blue)
        return l > 0.2
    }
}

extension View {
    /// Resolve this subtree in light tokens when `on` (see "Light islands"). One
    /// modifier either way, so an appearance flip never changes view identity (§9:
    /// a flip mid-game must not rebuild the game).
    func lightIsland(_ on: Bool, current: ColorScheme) -> some View {
        environment(\.colorScheme, on ? .light : current)
    }
}

#if os(iOS)
extension View {
    /// The grouped Form/List canvas (see `Palette.groupedBg`). Rows take
    /// `.listRowBackground(Tidbits.Palette.groupedRow)`.
    func tidbitsGroupedBackground() -> some View {
        scrollContentBackground(.hidden).background(Tidbits.Palette.groupedBg)
    }
}
#endif

extension View {
    func chunkyCard(fill: Color = Tidbits.Palette.surface, radius: CGFloat = Tidbits.Metric.radius) -> some View {
        modifier(ChunkyCard(fill: fill, radius: radius))
    }

    /// The WORK-SURFACE container (macOS-DESIGN §5.7): a hairline group, no
    /// shadow, no heavy border.
    ///
    /// `chunkyCard`'s 2.5px frame and hard drop shadow are a touch/ten-foot
    /// affordance. Wrapped around native Mac controls they were the single
    /// loudest source of the owner's "it looks like each item was designed
    /// independently of one another" — a sticker frame holding a system button.
    /// The game surface and the big screen keep `chunkyCard`; editors use this.
    func quietCard(fill: Color = Tidbits.Palette.surface, radius: CGFloat = 10) -> some View {
        self
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Tidbits.Palette.border.opacity(0.55), lineWidth: 1))
    }
}

// MARK: - Primary button style (big, tactile, presses into its shadow)

struct ChunkyButtonStyle: ButtonStyle {
    var fill: Color = Tidbits.Palette.coral
    var textColor: Color = Pop.coral.on
    var slab: Color = Tidbits.Palette.shadow
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(Tidbits.TypeRamp.l3)
            .foregroundStyle(textColor)
            .multilineTextAlignment(.center)   // a label that wraps at a large text size stays centred
            .padding(.horizontal, 14)          // ...and clear of the border
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: Tidbits.Metric.radius, style: .continuous).fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tidbits.Metric.radius, style: .continuous)
                    .strokeBorder(Tidbits.Palette.border, lineWidth: Tidbits.Metric.borderWidth)
            )
            .background(
                RoundedRectangle(cornerRadius: Tidbits.Metric.radius, style: .continuous)
                    .fill(slab)
                    .offset(x: pressed ? 0 : Tidbits.Metric.shadowOffset,
                            y: pressed ? 0 : Tidbits.Metric.shadowOffset)
            )
            .offset(x: pressed ? Tidbits.Metric.shadowOffset : 0,
                    y: pressed ? Tidbits.Metric.shadowOffset : 0)
            .animation(.snappy(duration: 0.08), value: pressed)
    }
}

/// A CONTROL-sized chunky button for toolbars / inline / secondary actions. `ChunkyButtonStyle`
/// is a full-width primary CTA (`maxWidth: .infinity` + 16pt padding + L3 font) — applying it to a
/// row of controls stretches and crowds them (the macOS "malformed buttons" bug). This one sizes to
/// its label, keeps the sticker border, and offers a `prominent` fill for the one primary action.
struct CompactButtonStyle: ButtonStyle {
    var fill: Color = Tidbits.Palette.surface
    var textColor: Color = Tidbits.Palette.ink
    var prominent: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        CompactBody(configuration: configuration, fill: fill, textColor: textColor, prominent: prominent)
    }

    /// A nested view so the style can hold `@State` for hover. macOS-DESIGN §5.7:
    /// a styled control still owes the pointer a response — a control that does not
    /// react to hover reads as a picture of a button, which was the true complaint
    /// behind "they look foreign," not the sticker border.
    private struct CompactBody: View {
        let configuration: Configuration
        let fill: Color
        let textColor: Color
        let prominent: Bool
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(Tidbits.TypeRamp.l5.weight(.bold))
                .foregroundStyle(textColor)
                // A button label is NEVER abbreviated. `lineLimit(1)` let a tight
                // row shrink the label into an ellipsis instead of the row wrapping
                // — owner, 2026-09-08: "make sure none of the buttons are
                // truncated/abreviated with an elipsis". The button takes the width
                // its words need; the CONTAINER is what has to give.
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, prominent ? 18 : 13)
                .padding(.vertical, prominent ? 10 : 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hovering && !pressed ? fill.opacity(0.82) : fill))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Tidbits.Palette.border, lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .opacity(isEnabled ? (pressed ? 0.75 : 1) : 0.4)
                .offset(y: pressed ? 1 : 0)
                .animation(.snappy(duration: 0.08), value: pressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
                #if os(macOS)
                .onHover { hovering = $0 && isEnabled }
                #endif
        }
    }
}

/// The cockpit's transport control (macOS-DESIGN §5.7): bigger than
/// `CompactButtonStyle`, because a host reaches for Reveal / Lock / Skip mid-show
/// in a dark room without looking. Same sticker vocabulary, a touch-sized target.
struct TransportButtonStyle: ButtonStyle {
    var fill: Color = Tidbits.Palette.surface
    var textColor: Color = Tidbits.Palette.ink
    func makeBody(configuration: Configuration) -> some View {
        TransportBody(configuration: configuration, fill: fill, textColor: textColor)
    }

    private struct TransportBody: View {
        let configuration: Configuration
        let fill: Color
        let textColor: Color
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(Tidbits.TypeRamp.l3)
                .foregroundStyle(isEnabled ? textColor : textColor.opacity(0.4))
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 22)
                .padding(.vertical, 13)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isEnabled ? (hovering && !pressed ? fill.opacity(0.85) : fill)
                                    : fill.opacity(0.45)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Tidbits.Palette.border.opacity(isEnabled ? 1 : 0.3),
                                  lineWidth: Tidbits.Metric.borderWidth))
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Tidbits.Palette.shadow.opacity(isEnabled ? 1 : 0.25))
                    .offset(x: pressed ? 0 : 3, y: pressed ? 0 : 3))
                .offset(x: pressed ? 3 : 0, y: pressed ? 3 : 0)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .animation(.snappy(duration: 0.08), value: pressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
                #if os(macOS)
                .onHover { hovering = $0 }
                #endif
        }
    }
}

/// An icon-only control that still looks designed: a bordered circle that reacts
/// to the pointer. macOS-DESIGN §5.6 — a naked `Image(systemName:)` at default
/// weight and colour was most of what the owner meant by "default icons without
/// any design". Every caller supplies `.help()` and an accessibility label.
struct RoundIconButtonStyle: ButtonStyle {
    var tint: Color = Tidbits.Palette.ink
    var diameter: CGFloat = 30
    func makeBody(configuration: Configuration) -> some View {
        IconBody(configuration: configuration, tint: tint, diameter: diameter)
    }

    private struct IconBody: View {
        let configuration: Configuration
        let tint: Color
        let diameter: CGFloat
        @Environment(\.isEnabled) private var isEnabled
        @State private var hovering = false

        var body: some View {
            let pressed = configuration.isPressed
            configuration.label
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isEnabled ? tint : tint.opacity(0.35))
                .frame(width: diameter, height: diameter)
                .background(Circle().fill(hovering && isEnabled
                                          ? Tidbits.Palette.surface
                                          : Tidbits.Palette.surface.opacity(0.0)))
                .overlay(Circle().strokeBorder(
                    isEnabled ? Tidbits.Palette.border.opacity(hovering ? 1 : 0.45)
                              : Tidbits.Palette.border.opacity(0.18),
                    lineWidth: 2))
                .contentShape(Circle())
                .opacity(pressed ? 0.6 : 1)
                .animation(.easeOut(duration: 0.12), value: hovering)
                #if os(macOS)
                .onHover { hovering = $0 }
                #endif
        }
    }
}

/// "1 game" / "2 games" — the count and its noun, agreeing.
///
/// Written after an adversarial pass found `DAY STREAK / 1 days` on a new
/// player's first Records screen, and then the same shape in five more places on
/// paths that really do reach 1: a season's last day ("Resets in 1 days"), a
/// player's first game ("See all 1 games"), and a Jeopardy board down to its
/// last clue ("1 points on the board") — that one on the PROJECTOR, in front of
/// a room. Interpolating `\(n) things` is the trap; this is the replacement.
///
/// English only, and deliberately: the app ships one language. When it doesn't,
/// this becomes an `AttributedString` with `inflect: true` and the call sites
/// don't move.
func pluralized(_ n: Int, _ singular: String, _ plural: String? = nil) -> String {
    "\(n) " + (n == 1 ? singular : (plural ?? singular + "s"))
}
