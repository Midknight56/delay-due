package com.midknightltd.delaydue.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class NameHintTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        TestShared.install()
        Shared.clear()
    }

    @After fun tearDown() {
        scope.cancel()
        TestShared.install()
        Shared.clear()
    }

    @Test fun showsTheAppHintWhenSet() {
        showSetup("""{"workspace_name_hint":"My job"}""")
        rule.onNodeWithText("My job").assertExists()
    }

    @Test fun showsTheShellHintWhenTheAppSetsNone() {
        showSetup("{}")
        rule.onNodeWithText("Studio").assertExists()
    }

    @Test fun showsTheShellHintWhenTheAppHintIsEmpty() {
        showSetup("""{"workspace_name_hint":""}""")
        rule.onNodeWithText("Studio").assertExists()
    }

    private fun showSetup(appStrings: String) {
        val shellReader = Shared.reader
        Shared.reader = { path -> if (path == "tables/strings.domain.en.json") appStrings else shellReader(path) }
        val core = DebugWorld(scope, online = false).core
        rule.setContent { DelayDueApp(core, Screen.Setup) }
    }
}
