package com.midknightltd.delaydue.ui

import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.v2.createComposeRule
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
class ControlColorsTest {
    @get:Rule val rule = createComposeRule()

    @Test fun nativeControlsUseTheAppPalette() {
        var expected = Color.Unspecified
        var colors = emptyMap<String, Color>()
        rule.setContent {
            ProvideAppPalette {
                val palette = Tokens.p
                val slider = SliderDefaults.colors()
                val actual = mapOf(
                    "slider thumb" to slider.thumbColor,
                    "slider active track" to slider.activeTrackColor,
                    "checkbox" to CheckboxDefaults.colors().checkedBoxColor,
                    "switch" to SwitchDefaults.colors().checkedTrackColor,
                    "radio button" to RadioButtonDefaults.colors().selectedColor,
                )
                SideEffect {
                    expected = palette.accent
                    colors = actual
                }
            }
        }
        rule.runOnIdle {
            assertEquals(5, colors.size)
            for ((part, color) in colors) assertEquals(expected, color, part)
        }
    }

    @Test
    @Config(qualifiers = "notnight")
    fun chartSeriesUseTheLightPalette() = checkChartSeries(Palette.default)

    @Test
    @Config(qualifiers = "night")
    fun chartSeriesUseTheDarkPalette() = checkChartSeries(GeneratedTheme.dark ?: Palette.default)

    private fun checkChartSeries(expected: Palette) {
        var actual = emptyList<Color>()
        rule.setContent {
            ProvideAppPalette {
                val series = AppTheme.seriesColors()
                SideEffect { actual = series }
            }
        }
        rule.runOnIdle {
            assertEquals(expected.seriesColors(), actual)
            assertTrue(actual.isNotEmpty())
        }
    }
}
