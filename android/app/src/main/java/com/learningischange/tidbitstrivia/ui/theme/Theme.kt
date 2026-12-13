package com.learningischange.tidbitstrivia.ui.theme

import android.app.Activity
import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.ButtonColors
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ColorScheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.core.view.WindowCompat

/** Settings > Appearance (key `tidbits.appearance`, DARK-MODE-DESIGN §7). */
enum class Appearance(val key: String, val label: String) {
    SYSTEM("system", "System"), LIGHT("light", "Light"), DARK("dark", "Dark");
    companion object { fun of(key: String?) = entries.firstOrNull { it.key == key } ?: SYSTEM }
}

/** Resolves the setting against the device. Android TV is always dark (D7, like tvOS). */
@Composable
fun Appearance.isDark(tv: Boolean): Boolean = when {
    tv -> true
    this == Appearance.DARK -> true
    this == Appearance.LIGHT -> false
    else -> isSystemInDarkTheme()
}

/**
 * App theme — brand-first; dynamic color (Material You) opt-in only (ANDROID-DESIGN §6.1).
 * Every neutral comes from [TidbitsColors] (§6.2); the M3 roles are mapped onto the same
 * values so stock components (sheets, dialogs, the bar and rail, text fields) sit on the
 * same board as the sticker cards.
 */
@Composable
fun AppTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    dynamicColor: Boolean = false,
    content: @Composable () -> Unit,
) {
    val tokens = if (darkTheme) DarkTidbits else LightTidbits
    val brand = brandScheme(tokens)
    val colorScheme = if (dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        // Material You recolours the accents only; the board stays ours.
        val ctx = LocalContext.current
        val dyn = if (darkTheme) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
        brand.copy(primary = dyn.primary, onPrimary = dyn.onPrimary,
            secondaryContainer = dyn.secondaryContainer, onSecondaryContainer = dyn.onSecondaryContainer)
    } else brand

    // System-bar icon contrast. MainActivity deliberately does not call enableEdgeToEdge()
    // (it drags in APIs Android 15 deprecated), so the icon appearance is set here, where
    // `darkTheme` is the RESOLVED theme and an in-app override is tracked too.
    val view = LocalView.current
    if (!view.isInEditMode) {
        val activity = view.context as? Activity
        if (activity != null) {
            SideEffect {
                WindowCompat.getInsetsController(activity.window, view).apply {
                    isAppearanceLightStatusBars = !darkTheme
                    isAppearanceLightNavigationBars = !darkTheme
                }
            }
        }
    }

    CompositionLocalProvider(LocalTidbits provides tokens) {
        MaterialTheme(colorScheme = colorScheme, typography = AppTypography, content = content)
    }
}

/**
 * Light tokens for everything inside a light pop card (DARK-MODE-DESIGN §12.3, the "light
 * island"): a yellow or coral card is the same card in both modes, so its contents resolve
 * light even on the dark board. Decided by measured luminance, never by colour equality.
 */
@Composable
fun LightIsland(content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalTidbits provides LightTidbits) {
        MaterialTheme(colorScheme = brandScheme(LightTidbits), typography = AppTypography, content = content)
    }
}

/** True when [fill], composited over the current surface, is light enough to need light tokens. */
@Composable
@ReadOnlyComposable
fun isLightFill(fill: Color): Boolean =
    fill.compositeOver(LocalTidbits.current.surface).luminance() > 0.2f

/** Pop the current card is filled with, so its text can ask for [popTitle] / [popBody]. */
val LocalPopFill = staticCompositionLocalOf<Color?> { null }

/** Title or icon on a pop: white where white clears 3:1 (coral, blue, grape: D4), else ink. */
fun onAccentTitle(fill: Color): Color =
    if (contrast(Color.White, fill) >= 3.0) Color.White else InkFixed

/** Body text on a pop: whichever of ink or white contrasts more (ink on coral/teal/pink/yellow/mint). */
fun onAccent(fill: Color): Color =
    if (contrast(InkFixed, fill) >= contrast(Color.White, fill)) InkFixed else Color.White

val popTitle: Color @Composable @ReadOnlyComposable get() = LocalPopFill.current?.let { onAccentTitle(it) } ?: Ink
val popBody: Color @Composable @ReadOnlyComposable get() = LocalPopFill.current?.let { onAccent(it) } ?: Ink

/** A pop used AS TEXT or as a small icon on the page: the measured text variant. */
@Composable
@ReadOnlyComposable
fun accentText(c: Color): Color {
    val dark = LocalTidbits.current.isDark
    return popText(c, dark) ?: if (dark) c else lerp(c, InkFixed, 0.45f)
}

/** Text buttons are interactive text, so they are blue text (P8), not coral (2.74:1 on cream). */
@Composable
fun linkButtonColors(): ButtonColors = ButtonDefaults.textButtonColors(contentColor = accentText(Pops.blue))

private fun contrast(a: Color, b: Color): Double {
    val la = a.luminance() + 0.05
    val lb = b.luminance() + 0.05
    return if (la > lb) la / lb else lb / la
}

private fun brandScheme(t: TidbitsColors): ColorScheme {
    // Coral is the CTA fill in both modes; text on it is ink (D4: white on coral is 3.03:1).
    val selection = t.selectionTint
    return if (t.isDark) darkColorScheme(
        primary = BrandPrimary, onPrimary = InkFixed,
        secondary = BrandSecondary, onSecondary = Color.White,
        tertiary = BrandTertiary, onTertiary = Color.White,
        secondaryContainer = selection, onSecondaryContainer = t.ink,
        background = t.bg, onBackground = t.ink,
        surface = t.surface, onSurface = t.ink,
        surfaceVariant = t.bgDeep, onSurfaceVariant = t.inkSoft,
        surfaceContainerLowest = t.bgDeep, surfaceContainerLow = t.bg,
        surfaceContainer = t.surface, surfaceContainerHigh = t.surfaceRaised,
        surfaceContainerHighest = t.surfaceRaised,
        outline = t.inkSoft, outlineVariant = t.border.copy(alpha = 0.35f),
        inverseSurface = t.ink, inverseOnSurface = t.bg,
        scrim = Color.Black,
    ) else lightColorScheme(
        primary = BrandPrimary, onPrimary = InkFixed,
        secondary = BrandSecondary, onSecondary = Color.White,
        tertiary = BrandTertiary, onTertiary = Color.White,
        secondaryContainer = selection, onSecondaryContainer = t.ink,
        background = t.bg, onBackground = t.ink,
        surface = t.surface, onSurface = t.ink,
        surfaceVariant = t.bgDeep, onSurfaceVariant = t.inkSoft,
        surfaceContainerLowest = t.surface, surfaceContainerLow = t.bg,
        surfaceContainer = t.surface, surfaceContainerHigh = t.surfaceRaised,
        surfaceContainerHighest = t.bgDeep,
        outline = t.inkSoft, outlineVariant = t.border.copy(alpha = 0.25f),
        inverseSurface = t.ink, inverseOnSurface = t.bg,
    )
}
