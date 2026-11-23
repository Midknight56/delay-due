package com.midknightltd.delaydue.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import com.midknightltd.delaydue.data.deleteAllData
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.runBlocking
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

/**
 * After Delete my data the app starts over at the tour, as web does (account.ts reloads the page). The 18 Nov emulator
 * walk: Android stayed on More with an empty list.
 */
@RunWith(RobolectricTestRunner::class)
class AfterDeleteTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() { TestShared.install() }

    @Test fun afterTheDeleteTheTourShows() {
        val w = DebugWorld(CoroutineScope(SupervisorJob() + Dispatchers.Main))
        runBlocking { w.core.start() }
        Seed.workspace(w.core)
        rule.setContent { DelayDueApp(core = w.core, initialScreen = Screen.Main(MainTab.More)) }
        rule.waitForIdle()
        rule.runOnIdle { w.core.deleteAllData() }
        rule.waitForIdle()
        rule.onNodeWithText(S.tourCopy(1, title = true)).assertExists("the tour shows after the delete, as on web")
    }
}
