package com.midknightltd.delaydue.ui

import androidx.activity.ComponentActivity
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.data.updateCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ShellPortPicturesTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @OptIn(ExperimentalMaterial3Api::class)
    private fun showHome(fontScale: Float) {
        RuntimeEnvironment.setFontScale(fontScale)
        val core = DebugWorld(scope, signedIn = true, today = "2026-11-24").core
        runBlocking { core.start() }
        Seed.workspace(core)
        val workspaceId = checkNotNull(core.workspace.value.record).id
        listOf("ZZ123", "ZZ456", "ZZ789").forEachIndexed { index, flight ->
            val id = checkNotNull(core.createCase(workspaceId))
            checkNotNull(core.updateCase(workspaceId, id) { draft ->
                JsonObject(draft + mapOf(
                    "flight_no" to JsonPrimitive(flight),
                    "incident_date" to JsonPrimitive("2026-11-${23 - index}"),
                ))
            })
        }
        rule.setContent {
            CompositionLocalProvider(LocalRippleConfiguration provides null) {
                DelayDueApp(core)
            }
        }
    }

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun homeAt200Percent() {
        showHome(2f)
        CaptureKit.save(rule, "shell-port/android-home-320-200")
    }

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun moreAt200Percent() {
        showHome(2f)
        rule.onNode(hasText(S("tab.more")) and hasClickAction()).performClick()
        CaptureKit.save(rule, "shell-port/android-more-320-200")
    }

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun airlineWordsAt200Percent() {
        showHome(2f)
        rule.onNode(hasTestTag("case-row") and hasText("ZZ123")).performScrollTo().performClick()
        rule.onNode(hasText(S("case.words")) and hasClickAction()).performScrollTo().performClick()
        CaptureKit.save(rule, "shell-port/android-sheet-320-200")
    }

    @Test
    @Config(qualifiers = "w320dp-h640dp-notnight-xxhdpi")
    fun tabBarAt200Percent() {
        showHome(2f)
        CaptureKit.save(rule, "shell-port/android-tabbar-320-200")
    }

    @Test
    @Config(qualifiers = "w390dp-h844dp-notnight-xxhdpi")
    fun homeAtDefaultTextSize() {
        showHome(1f)
        CaptureKit.save(rule, "shell-port/android-home-390")
    }
}
