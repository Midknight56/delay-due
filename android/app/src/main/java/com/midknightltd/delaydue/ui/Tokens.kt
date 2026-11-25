package com.midknightltd.delaydue.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

data class Palette(
    val name: String,
    val dark: Boolean,
    val background: Color,
    val surface: Color,
    val raised: Color,
    val text: Color,
    val secondText: Color,
    val secondOnRaised: Color,
    val line: Color,
    val main: Color,
    val mainText: Color,
    val deviceChip: Color,
    val deviceChipText: Color,
    val cloudChip: Color,
    val cloudChipText: Color,
    val waiting: Color,
    val waitingText: Color,
    val error: Color,
    val errorOnRaised: Color,
    val accent: Color,
    val focus: Color,
    val shade: Color,
    private val series: List<Color>,
    // Optional roles from the 2026-11-24 redesign; theme.mjs writes them, with the same fallbacks.
    val hair: Color = line,
    val ok: Color = text,
    val accentText: Color = text,
) {
    fun seriesColors(): List<Color> = series

    companion object {
        val default: Palette get() = GeneratedTheme.light
    }
}

private val LocalPalette = staticCompositionLocalOf { Palette.default }

@Composable
internal fun ProvideAppPalette(content: @Composable () -> Unit) {
    val palette = if (isSystemInDarkTheme()) GeneratedTheme.dark ?: Palette.default else Palette.default
    val controls = remember(palette) {
        val base = if (palette.dark) darkColorScheme() else lightColorScheme()
        base.copy(
            primary = palette.accent,
            onPrimary = palette.background,
            primaryContainer = palette.background,
            onPrimaryContainer = palette.text,
            secondary = palette.focus,
            secondaryContainer = palette.raised,
            surface = palette.surface,
            onSurface = palette.text,
            surfaceContainerHighest = palette.raised,
            onSurfaceVariant = palette.line,
            outline = palette.line,
            inverseSurface = palette.text,
            inverseOnSurface = palette.background,
            error = palette.error,
            onError = palette.background,
        )
    }
    CompositionLocalProvider(LocalPalette provides palette) {
        MaterialTheme(colorScheme = controls, content = content)
    }
}

object Tokens {
    val p: Palette @Composable get() = LocalPalette.current

    val inner = 8.dp
    val edge = 16.dp
    val gap = 12.dp
    val touch = 48.dp
    val buttonHeight = 52.dp
    val chipHeight = 28.dp
    val corner = 14.dp
    val outline = 2.dp
    val hairline = 1.dp
    /** True when the app's boards draw its status chips with no fill of their own and a line edge. */
    val plainChipEdged = false
    /** True when the app's boards set titles, buttons and Back in capitals (only the drawn letters change). */
    val capitals = false
    /** False when the app's boards draw buttons flat, with no raised bottom edge. */
    val raisedButtons = true
}

object AppTheme {
    val pal: Palette @Composable get() = Tokens.p

    @Composable
    fun seriesColors(): List<Color> = pal.seriesColors()
}

typealias AppType = Type

// Words colours, read 4.5 to 1 on the background, surface and raised card (ThemeContrastTest). They were the device
// chip's and the waiting chip's fills; a fill is deviceChip or waiting by name.
val Palette.success: Color get() = ok
val Palette.warning: Color get() = waitingText
