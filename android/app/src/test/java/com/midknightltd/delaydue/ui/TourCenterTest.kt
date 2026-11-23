package com.midknightltd.delaydue.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.logic.Shared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.math.abs
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class TourCenterTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() {
        TestShared.install()
        Shared.clear()
    }

    @Test fun eachCardTitleIsCenteredInTheRoot() {
        val world = DebugWorld(CoroutineScope(SupervisorJob() + Dispatchers.Main))
        rule.setContent { DelayDueApp(world.core, initialScreen = Screen.Tour) }

        for (card in 1..3) {
            val title = rule.onNodeWithText(S.tourCopy(card, title = true)).fetchSemanticsNode().boundsInRoot
            val root = rule.onRoot().fetchSemanticsNode().boundsInRoot
            val titleCenter = (title.left + title.right) / 2f
            val rootCenter = (root.left + root.right) / 2f
            assertTrue(
                abs(titleCenter - rootCenter) <= 2f,
                "card $card title center $titleCenter px differs from root center $rootCenter px"
            )
            if (card < 3) rule.onNodeWithText(S("common.next")).performClick()
        }
    }

    @Test fun appTourCopyOverridesAndMissingCopyFallsBackToShell() {
        val shellReader = Shared.reader
        Shared.reader = { path -> if (path == "tables/strings.domain.en.json") """{"app.tour.1.title":"Your hours, kept by you.","app.tour.1.line":"Track every shift."}""" else shellReader(path) }
        Shared.clear()
        val world = DebugWorld(CoroutineScope(SupervisorJob() + Dispatchers.Main))
        rule.setContent { DelayDueApp(world.core, initialScreen = Screen.Tour) }
        rule.onNodeWithText("Your hours, kept by you.").assertExists()
        rule.onNodeWithText("Track every shift.").assertExists()
        rule.onNodeWithText(S("common.next")).performClick()
        rule.onNodeWithText(S("tour.2.title")).assertExists()
        rule.onNodeWithText(S("common.next")).performClick()
        rule.onNodeWithText(S("tour.3.line")).assertExists()
    }
}
