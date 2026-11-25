package com.midknightltd.delaydue.ui

import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeUp
import androidx.compose.ui.test.onLast
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.delaydue.data.*
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/**
 * A 320 x 568 dp phone at a true 200% text size, with its own bars (24 dp above, 48 dp below), the model download bar
 * and a 260 dp keyboard open: on each form, every text field with focus shows whole inside the part of the screen the
 * keyboard leaves, with nothing pinned on top of it, the page over the keyboard keeps a quarter of the screen, and the
 * form's main button can be brought there, whole.
 */
@RunWith(ParameterizedRobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h568dp-xxhdpi")
class KeyboardRoomTest(private val form: String) {
    companion object {
        const val KEYBOARD = 260

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> = listOf("flight", "words", "evidence", "workspace").map { arrayOf<Any>(it) }
    }

    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() { TestShared.install(); RuntimeEnvironment.setFontScale(2f); LinearFont.on(2f) }
    @After fun tearDown() { LinearFont.off(); scope.cancel() }

    private fun bars(keyboard: Boolean) {
        val d = rule.density.density
        rule.runOnUiThread {
            val b = WindowInsetsCompat.Builder()
                .setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, (24 * d).toInt(), 0, 0))
                .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, (48 * d).toInt()))
            if (keyboard) {
                b.setInsets(WindowInsetsCompat.Type.ime(), Insets.of(0, 0, 0, (KEYBOARD * d).toInt()))
                b.setVisible(WindowInsetsCompat.Type.ime(), true)
            }
            ViewCompat.dispatchApplyWindowInsets(rule.activity.findViewById<ViewGroup>(android.R.id.content), b.build())
        }
        rule.waitForIdle()
    }

    private fun SemanticsNode.viewport(): Rect? {
        var p = parent
        while (p != null) {
            if (p.config.contains(SemanticsProperties.VerticalScrollAxisRange)) return p.boundsInRoot
            p = p.parent
        }
        return null
    }

    private fun SemanticsNode.inside(tag: String): Boolean {
        var p: SemanticsNode? = this
        while (p != null) {
            if (p.config.getOrElseNullable(SemanticsProperties.TestTag) { null } == tag) return true
            p = p.parent
        }
        return false
    }

    /** What hides [node]: the keyboard, the edge of its scroll area, or a pinned bottom bar. Empty when it shows whole. */
    private fun covers(node: SemanticsNode, name: String): List<String> {
        val d = rule.density.density
        val root = rule.onRoot(useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        val shown = root.bottom - KEYBOARD * d
        val r = node.boundsInRoot
        val out = mutableListOf<String>()
        fun dp(v: Float) = (v / d).toInt()
        // Shown whole: what is on screen is as tall as the thing itself. A box taller than the room over the keyboard
        // (a long note) cannot be, so a quarter of the screen of it is enough.
        val tall = node.size.height > shown - 24 * d
        val whole = if (tall) r.height / d >= 568f / 4f else r.height + 1f >= node.size.height
        if (!whole) out += "$name shows ${dp(r.height)} of ${dp(node.size.height.toFloat())} dp"
        if (r.bottom > shown + 0.5f) out += "$name ends at ${dp(r.bottom)} dp, under the keyboard (from ${dp(shown)})"
        node.viewport()?.let { v ->
            if (r.top < v.top - 0.5f || r.bottom > v.bottom + 0.5f) {
                out += "$name ${dp(r.top)} to ${dp(r.bottom)} dp, its scroll area shows ${dp(v.top)} to ${dp(v.bottom)}"
            }
            if (v.bottom > shown + 0.5f) out += "$name: its scroll area runs under the keyboard (to ${dp(v.bottom)}, keyboard from ${dp(shown)})"
        }
        if (!node.inside("bottom-action")) {
            rule.onAllNodes(hasTestTag("bottom-action"), useUnmergedTree = true).fetchSemanticsNodes().forEach { bar ->
                if (bar.boundsInRoot.overlaps(r)) out += "$name ${dp(r.top)} to ${dp(r.bottom)} dp, the pinned bar covers it from ${dp(bar.boundsInRoot.top)}"
            }
        }
        return out
    }

    @Test fun eachFieldAndItsButtonShowWithTheKeyboardOpen() {
        val w = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.DOWNLOADING), signedIn = true)
        runBlocking { w.core.start(); w.core.gate.refresh() }
        Seed.workspace(w.core)
        val id = checkNotNull(w.core.createCase(checkNotNull(w.core.workspace.value.record).id))
        val (start, button) = when (form) {
            "flight" -> Screen.Case(id, CaseSection.Flight) to S("flight.save")
            "words" -> Screen.Case(id, CaseSection.Words) to S("words.confirm")
            "evidence" -> Screen.Case(id, CaseSection.Evidence) to S("evidence.add_note")
            else -> Screen.Main(MainTab.More) to S("common.save")
        }
        rule.setContent { DelayDueApp(w.core, start) }
        rule.waitForIdle()
        bars(keyboard = false)
        assertEquals("model bar", 1, rule.onAllNodes(hasTestTag("model-bar"), useUnmergedTree = true).fetchSemanticsNodes().size)
        if (form == "workspace") {
            rule.onNode(hasTestTag("more-workspace")).performScrollTo().performClick()
            rule.waitForIdle()
        }

        val editable = SemanticsMatcher.keyIsDefined(SemanticsProperties.EditableText)
        val count = rule.onAllNodes(editable).fetchSemanticsNodes().size
        assertTrue("$form: text fields", count > 0)
        val faults = mutableListOf<String>()
        for (i in 0 until count) {
            bars(keyboard = false)
            val field = rule.onAllNodes(editable)[i]
            field.performScrollTo().performClick()
            bars(keyboard = true)
            field.performScrollTo()
            rule.waitForIdle()
            val node = field.fetchSemanticsNode()
            val label = node.config.getOrElseNullable(SemanticsProperties.Text) { emptyList() }.orEmpty().joinToString(" ").ifBlank { "field ${i + 1}" }
            faults += covers(node, "field \"$label\"")
            if (i == 0) CaptureKit.save(rule, "keyboard/$form")
        }
        // The page over the keyboard keeps a quarter of the screen (568 / 4 = 142 dp), as without the keyboard.
        bars(keyboard = true)
        val d = rule.density.density
        rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange), useUnmergedTree = true)
            .fetchSemanticsNodes().map { it.boundsInRoot.height / d }
            .also { CaptureKit.save(rule, "keyboard/$form-room") }
            .filter { it < 568f / 4f }.forEach { faults += "the page over the keyboard is ${it.toInt()} dp (needs 142)" }
        // The whole button (its frame, not only its words), as one node of the merged tree.
        val b = rule.onAllNodes(hasText(button) and hasClickAction())[0]
        if (b.fetchSemanticsNode().viewport() != null) runCatching { b.performScrollTo() }
        rule.waitForIdle()
        faults += covers(b.fetchSemanticsNode(), button)
        // For the picture: the page scrolled to its end, so the button shows with the room below it.
        b.fetchSemanticsNode().viewport()?.let {
            rule.onAllNodes(SemanticsMatcher.keyIsDefined(SemanticsProperties.VerticalScrollAxisRange)).onLast()
                .performTouchInput { swipeUp(startY = bottom * 0.9f, endY = top + 1f, durationMillis = 600) }
            rule.waitForIdle()
        }
        CaptureKit.save(rule, "keyboard/$form-button")
        assertEquals(form, emptyList<String>(), faults)
    }
}
