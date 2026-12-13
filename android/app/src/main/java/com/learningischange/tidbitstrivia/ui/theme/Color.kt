package com.learningischange.tidbitstrivia.ui.theme

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

// The ONLY file in the app that may hold a colour literal (docs/DARK-MODE-DESIGN.md §4,
// Direction A "Die-cut"). Hues are in lockstep with Apple's Tidbits.Palette and the web
// :root blocks; contrast pairs are measured by docs/design/dark-mode/contrast.py.

val BrandPrimary = Color(0xFFFF5C5C)   // coral
val BrandSecondary = Color(0xFF2D5BFF) // blue
val BrandTertiary = Color(0xFF7C4DEF)  // grape (D4: #8B5CF6 failed white text at 4.23:1)

/** Ink that never themes: text on a light pop fill, the QR module, a deliberately dark slide. */
val InkFixed = Color(0xFF1A1714)

/** QR codes are always black modules on a white plate (DARK-MODE-DESIGN §6). */
val QrPlate = Color(0xFFFFFFFF)
val QrModule = Color(0xFF000000)

object Pops {
    val coral = Color(0xFFFF5C5C)
    val blue = Color(0xFF2D5BFF)
    val yellow = Color(0xFFFFC93C)
    val mint = Color(0xFF2FCB8A)
    val grape = Color(0xFF7C4DEF)
    val pink = Color(0xFFFF5DA2)
    val teal = Color(0xFF13B6C9) // sweep mode accent
    val all = listOf(coral, blue, yellow, mint, grape, pink)
    fun at(i: Int) = all[((i % all.size) + all.size) % all.size]
}

object AppSemantics {
    val Success = Color(0xFF2FCB8A)
    val Warning = Color(0xFFFFC93C)
    val Error = Color(0xFFFF5C5C)
}

/** The neutral token set; one instance per appearance (DARK-MODE-DESIGN §4). */
@Immutable
data class TidbitsColors(
    val isDark: Boolean,
    val bg: Color,
    val bgDeep: Color,
    val surface: Color,
    val surfaceRaised: Color,
    val ink: Color,
    val inkSoft: Color,
    val border: Color,
    val shadow: Color,
    val onInk: Color,
    val wrongTint: Color,
    val selectionTint: Color,
)

val LightTidbits = TidbitsColors(
    isDark = false,
    bg = Color(0xFFFBF3E4),
    bgDeep = Color(0xFFF3E7CE),
    surface = Color(0xFFFFFFFF),
    surfaceRaised = Color(0xFFFFFFFF),
    ink = Color(0xFF1A1714),
    inkSoft = Color(0xFF6B6157),
    border = Color(0xFF1A1714),
    shadow = Color(0xFF1A1714),
    onInk = Color(0xFFFFFFFF),
    wrongTint = Color(0xFFF3D1CD),
    selectionTint = Color(0xFFDCE4FF),
)

val DarkTidbits = TidbitsColors(
    isDark = true,
    bg = Color(0xFF2A2521),
    bgDeep = Color(0xFF1E1A17),
    surface = Color(0xFF3A342E),
    surfaceRaised = Color(0xFF453E37),
    ink = Color(0xFFF7EFE2),
    inkSoft = Color(0xFFC8BDAE),
    border = Color(0xFFE6DCCB),
    shadow = Color(0xFF080706),
    onInk = Color(0xFF1A1714),
    wrongTint = Color(0xFF713F3B),
    selectionTint = Color(0xFF3A4675),
)

val LocalTidbits = staticCompositionLocalOf { LightTidbits }

// Resolved tokens. `Ink` is the theme's ink: near-black on paper, cream on the charcoal
// board, and near-black again inside a light pop card (ChunkyCard's light island).
val Ink: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.ink
val InkSoft: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.inkSoft
val Edge: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.border
val Slab: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.shadow
val OnInk: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.onInk
val WrongTint: Color @Composable @ReadOnlyComposable get() = LocalTidbits.current.wrongTint

/** A pop used AS TEXT (§4 dark values, §12.1 light values). Same hue, legible on the page. */
internal fun popText(c: Color, dark: Boolean): Color? = when (c) {
    Pops.coral -> if (dark) Color(0xFFFF8A85) else Color(0xFFC42B2B)
    Pops.blue -> if (dark) Color(0xFF93AAFF) else Color(0xFF2049E8)
    Pops.mint -> if (dark) Color(0xFF5FDDA6) else Color(0xFF187049)
    Pops.grape -> if (dark) Color(0xFFBBA1FF) else Color(0xFF6B3FE0)
    Pops.pink -> if (dark) Color(0xFFFF8FBF) else Color(0xFFC41A63)
    Pops.teal -> if (dark) Color(0xFF4FD3E2) else Color(0xFF0B7380)
    Pops.yellow -> if (dark) Color(0xFFFFD266) else InkFixed
    else -> null
}
