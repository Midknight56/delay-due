package com.midknightltd.delaydue.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import com.midknightltd.hybridkit.a11y.Contrast
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

class ThemeContrastTest {
    private fun pair(name: String, text: Color, background: Color, large: Boolean = false) =
        Contrast.Pair(name, text.toArgb(), background.toArgb(), large)

    private fun pairs(p: Palette): List<Contrast.Pair> = listOf(
        pair("text on background", p.text, p.background),
        pair("text on surface", p.text, p.surface),
        pair("text on raised", p.text, p.raised),
        pair("secondText on background", p.secondText, p.background),
        pair("secondText on surface", p.secondText, p.surface),
        pair("secondText on raised", p.secondText, p.raised),
        pair("secondOnRaised on raised", p.secondOnRaised, p.raised),
        pair("mainText on main", p.mainText, p.main),
        pair("deviceChipText on deviceChip", p.deviceChipText, p.deviceChip),
        pair("cloudChipText on cloudChip", p.cloudChipText, p.cloudChip),
        pair("waitingText on waiting", p.waitingText, p.waiting),
        pair("error on background", p.error, p.background),
        pair("error on surface", p.error, p.surface),
        pair("error on raised", p.error, p.raised),
        pair("errorOnRaised on raised", p.errorOnRaised, p.raised),
        pair("error chip text on error", p.background, p.error),
        pair("error banner text on error", p.surface, p.error),
        pair("accent on background", p.accent, p.background, large = true),
        pair("line on background", p.line, p.background, large = true),
        pair("line on surface", p.line, p.surface, large = true),
        pair("line on raised", p.line, p.raised, large = true),
        pair("focus on background", p.focus, p.background, large = true),
        pair("focus on surface", p.focus, p.surface, large = true),
        pair("focus on raised", p.focus, p.raised, large = true),
        pair("focus on waiting", p.focus, p.waiting, large = true),
        // Filled chips draw no edge (boards of 24 Nov 2026); an edged chip sits on the surface, so line on surface covers it.
        pair("ok on background", p.ok, p.background),
        pair("ok on surface", p.ok, p.surface),
        pair("ok on raised", p.ok, p.raised),
        pair("accentText on background", p.accentText, p.background),
        pair("accentText on surface", p.accentText, p.surface),
        pair("accentText on raised", p.accentText, p.raised),
        // Palette.success and Palette.warning are words colours: the app draws them as text, not as fills.
        pair("success on background", p.success, p.background),
        pair("success on surface", p.success, p.surface),
        pair("success on raised", p.success, p.raised),
        pair("warning on background", p.warning, p.background),
        pair("warning on surface", p.warning, p.surface),
    )

    @Test fun everyTextAndUiPairMeetsItsContrastFloor() {
        for (palette in listOfNotNull(Palette.default, GeneratedTheme.dark)) {
            assertEquals(emptyList(), Contrast.faults(pairs(palette)), "${palette.name} dark=${palette.dark}")
        }
    }

    @Test fun poorTextContrastNamesThePair() {
        val poor = Palette.default.copy(text = Color(0xFF999999), background = Color.White)
        assertTrue(Contrast.faults(pairs(poor)).any { it.startsWith("text on background:") && it.endsWith("needs 4.5") })
    }

    private val themeTable by lazy {
        val shared = File(System.getProperty("shared.dir"))
        val theme = shared.resolve("tables/theme.json").takeIf(File::exists)
            ?: shared.resolve("../web/kit/shell-theme.json")
        kotlinx.serialization.json.Json.parseToJsonElement(theme.readText()).jsonObject
    }

    private val themeName get() = themeTable.getValue("default").jsonPrimitive.content
    private val themePalette get() = themeTable.getValue("palettes").jsonObject.getValue(themeName).jsonObject

    @Test fun allThreeDelayPalettesMeetTheirContrastFloors() {
        val palettes = themeTable.getValue("palettes").jsonObject
        assertEquals("Boarding pass", themeName)
        assertEquals(setOf("Boarding pass", "Departure board", "Sky"), palettes.keys)
        for ((name, entry) in palettes) {
            val roles = entry.jsonObject.getValue("light").jsonObject
            fun color(role: String) = Color(0xff000000L or roles.getValue(role).jsonPrimitive.content.removePrefix("#").toLong(16))
            val palette = Palette.default.copy(
                background = color("background"), surface = color("surface"), raised = color("raised"),
                text = color("text"), secondText = color("second_text"), secondOnRaised = color("second_on_raised"),
                line = color("line"), main = color("main"), mainText = color("main_text"),
                deviceChip = color("device"), deviceChipText = color("device_text"),
                cloudChip = color("cloud"), cloudChipText = color("cloud_text"),
                waiting = color("wait"), waitingText = color("wait_text"),
                error = color("error"), errorOnRaised = color("error_on_raised"),
                accent = color("accent"), focus = color("focus"), shade = color("shade"),
                // The optional roles fall back to text, as the app's palette loader does.
                ok = if (roles.containsKey("ok")) color("ok") else color("text"),
                accentText = if (roles.containsKey("accent_text")) color("accent_text") else color("text"),
            )
            assertEquals(emptyList(), Contrast.faults(pairs(palette)), name)
            val series = entry.jsonObject.getValue("series").jsonObject.getValue("light").jsonArray
            assertTrue(series.size in 2..8, name)
            assertEquals(series.size, series.distinct().size, name)
            for (sample in series) {
                val argb = (0xff000000L or sample.jsonPrimitive.content.removePrefix("#").toLong(16)).toInt()
                assertTrue(Contrast.ratio(argb, palette.surface.toArgb()) >= 3, "$name series $sample")
            }
        }
    }

    @Test fun theDefaultUsesTheShellColors() {
        val light = themePalette.getValue("light").jsonObject
        val palette = Palette.default
        assertEquals(themeName, palette.name)
        for ((role, color) in mapOf("main" to palette.main, "background" to palette.background, "accent" to palette.accent)) {
            val expected = light.getValue(role).jsonPrimitive.content.removePrefix("#").toLong(16)
            assertEquals((0xff000000L or expected).toInt(), color.toArgb(), role)
        }
    }

    @Test fun generatedSeriesAreReadableAndUseRoleDefaults() {
        val configured = themePalette["series"]?.jsonObject
        val dark = if (themePalette["dark"] != null || configured?.get("dark") != null) {
            assertNotNull(GeneratedTheme.dark)
        } else {
            Palette.default
        }
        for ((mode, palette) in listOf("light" to Palette.default, "dark" to dark)) {
            val colors = palette.seriesColors()
            assertTrue(colors.size in 2..8, mode)
            assertEquals(colors, colors.distinct(), mode)
            assertEquals(emptyList(), Contrast.faults(colors.mapIndexed { index, color ->
                pair("series ${index + 1} on surface", color, palette.surface, large = true)
            }), mode)

            val explicit = configured?.get(mode) ?: configured?.get("light")
            if (explicit != null) {
                val expected = explicit.jsonArray.map {
                    Color(0xff000000L or it.jsonPrimitive.content.removePrefix("#").toLong(16))
                }
                assertEquals(expected, colors, mode)
            } else {
                // error is never a default slice: a slice is not an error.
                val expected = listOf(palette.accent, palette.main, palette.text, palette.secondText)
                    .distinct().filter { Contrast.ratio(it.toArgb(), palette.surface.toArgb()) >= 3 }
                assertEquals(expected, colors.take(expected.size), mode)
                assertEquals(maxOf(expected.size, 2), colors.size, mode)
            }
        }
    }

    @Test fun noRawColoursInUiSources() {
        val literals = Regex("""\b0x[0-9a-fA-F]{6,8}\b|\bColor\.(?:Black|White|Red|Green|Blue|Yellow|Cyan|Magenta|Gray|DarkGray|LightGray)\b|\bColor\(\s*\d""")
        val faults = File("src/main/java/com/midknightltd/delaydue/ui").walkTopDown()
            .filter { it.isFile && it.extension == "kt" }
            .flatMap { file -> file.readLines().mapIndexedNotNull { index, line ->
                if (literals.containsMatchIn(line)) "${file.name}:${index + 1}: ${line.trim()}" else null
            } }.toList()
        assertEquals(emptyList(), faults)
    }
}
