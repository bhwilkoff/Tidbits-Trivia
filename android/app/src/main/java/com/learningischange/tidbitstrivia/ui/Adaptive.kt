package com.learningischange.tidbitstrivia.ui

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.material3.adaptive.currentWindowAdaptiveInfo
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.window.core.layout.WindowSizeClass

// ANDROID-DESIGN §9 (adaptive layout) and §10 (font scale). Every rule here keys on the
// MEASURED width the layout is given and the font scale, never on the device, so a phone,
// an unfolded foldable, a tablet in split screen and a resized desktop window all get the
// same answer for the same space.

object ReadableWidth {
    /** One readable column of cards and prose. */
    val content = 640.dp
    /** A screen that is one form or one decision (iOS-DESIGN §13.6). */
    val control = 520.dp
    /** A two-column screen's whole width; past this the columns just get longer lines. */
    val twoColumn = 1120.dp
    /** Content width needed for two columns at 100% text; scales with the font. */
    val twoColumnFloor = 700.dp
}

/** Font scale at which rows of peers become columns (Android's 150% step and above). */
const val REFLOW_FONT_SCALE = 1.5f

@Composable
@ReadOnlyComposable
fun fontScale(): Float = LocalDensity.current.fontScale

/** True at the accessibility font sizes: rows of peers stack, grids drop columns. */
@Composable
@ReadOnlyComposable
fun largeText(): Boolean = LocalDensity.current.fontScale >= REFLOW_FONT_SCALE

/** The window is wider than it is tall (measured shape, not the device's orientation). */
@Composable
@ReadOnlyComposable
fun wideWindow(): Boolean = LocalConfiguration.current.let { it.screenWidthDp > it.screenHeightDp }

/** Material's navigation rail breakpoint: medium width (600dp) and up, off TV. */
@Composable
fun useNavigationRail(): Boolean =
    currentWindowAdaptiveInfo().windowSizeClass
        .isWidthAtLeastBreakpoint(WindowSizeClass.WIDTH_DP_MEDIUM_LOWER_BOUND)

/**
 * Caps a full-width screen column at a readable width and centres it. Put it AFTER
 * `verticalScroll` so the scroll container stays full width (the margins still scroll).
 * A no-op on TV, whose layouts were tuned for the ten-foot screen.
 */
@Composable
fun Modifier.readable(max: Dp = ReadableWidth.content): Modifier =
    if (isTv()) this else this.fillMaxWidth().wrapContentWidth(Alignment.CenterHorizontally).widthIn(max = max)

interface ColumnsScope {
    /** Places this child in the second column when the layout has room for two. */
    fun Modifier.secondColumn(): Modifier = this.then(SecondColumnMarker)
}

private object ColumnsScopeInstance : ColumnsScope

private object SecondColumnMarker : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any = SecondColumnMarker
}

/**
 * ONE layout for one and two columns (the Android port of iOS `ColumnsLayout`, Decision 062).
 * Children are declared in the phone order; those tagged `secondColumn()` move to the right
 * when the layout is at least [ReadableWidth.twoColumnFloor] x font scale wide (and
 * [requireWide] holds). Because the arrangement is chosen at MEASURE time, a fold, resize,
 * rotation or text-size change moves views and never rebuilds them: a typed answer, a scroll
 * position and an open sheet all survive.
 */
@Composable
fun ColumnsLayout(
    modifier: Modifier = Modifier,
    allowTwo: Boolean = true,
    requireWide: Boolean = false,
    spacing: Dp = 16.dp,
    gutter: Dp = 24.dp,
    horizontalAlignment: Alignment.Horizontal = Alignment.Start,
    content: @Composable ColumnsScope.() -> Unit,
) {
    val scale = maxOf(1f, fontScale())
    val wideOk = !requireWide || wideWindow()
    Layout(content = { ColumnsScopeInstance.content() }, modifier = modifier) { measurables, constraints ->
        val maxW = if (constraints.hasBoundedWidth) constraints.maxWidth else constraints.minWidth
        val two = allowTwo && wideOk && maxW >= (ReadableWidth.twoColumnFloor * scale).roundToPx()
        val gap = spacing.roundToPx()
        if (!two) {
            val cs = Constraints(minWidth = 0, maxWidth = maxW)
            val ps = measurables.map { it.measure(cs) }
            val h = ps.sumOf { it.height } + gap * (ps.size - 1).coerceAtLeast(0)
            layout(maxW, h) {
                var y = 0
                ps.forEach { p ->
                    p.placeRelative(horizontalAlignment.align(p.width, maxW, LayoutDirection.Ltr), y)
                    y += p.height + gap
                }
            }
        } else {
            val g = gutter.roundToPx()
            val colW = (maxW - g) / 2
            val cs = Constraints(minWidth = 0, maxWidth = colW)
            val placed = measurables.map { (it.parentData === SecondColumnMarker) to it.measure(cs) }
            fun heightOf(right: Boolean) = placed.filter { it.first == right }.let { col ->
                col.sumOf { it.second.height } + gap * (col.size - 1).coerceAtLeast(0)
            }
            val h = maxOf(heightOf(false), heightOf(true))
            layout(maxW, h) {
                var yl = 0; var yr = 0
                placed.forEach { (right, p) ->
                    val x0 = if (right) colW + g else 0
                    val x = x0 + horizontalAlignment.align(p.width, colW, LayoutDirection.Ltr)
                    if (right) { p.placeRelative(x, yr); yr += p.height + gap } else { p.placeRelative(x, yl); yl += p.height + gap }
                }
            }
        }
    }
}
