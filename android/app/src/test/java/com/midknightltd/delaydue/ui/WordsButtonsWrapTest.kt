package com.midknightltd.delaydue.ui

import androidx.activity.ComponentActivity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

// On Airline's words at 320 dp with text at 200%, Paste, Type and Photo each keep their word on one line: when they do
// not fit side by side they move to a new row, they never break a word ("Pho / to" before).
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WordsButtonsWrapTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun pasteTypeAndPhotoKeepEachWordWholeAt200Percent() {
        RuntimeEnvironment.setFontScale(2f)
        val core = DebugWorld(scope, signedIn = true, today = "2026-11-24").core
        runBlocking { core.start() }
        Seed.workspace(core)
        checkNotNull(core.createCase(checkNotNull(core.workspace.value.record).id))
        rule.setContent { DelayDueApp(core) }
        rule.onNode(hasTestTag("case-row")).performScrollTo().performClick()
        rule.onNode(hasText(S("case.words")) and hasClickAction()).performScrollTo().performClick()
        for (key in listOf("words.paste", "words.type", "words.photo")) {
            val node = rule.onNodeWithText(S(key)).fetchSemanticsNode()
            val out = mutableListOf<TextLayoutResult>()
            node.config[SemanticsActions.GetTextLayoutResult].action?.invoke(out)
            assertEquals("${S(key)} lines", 1, out.single().lineCount)
        }
    }
}
