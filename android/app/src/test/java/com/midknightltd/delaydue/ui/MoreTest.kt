package com.midknightltd.delaydue.ui

import androidx.compose.runtime.CompositionLocalProvider
import com.midknightltd.delaydue.data.*
import com.midknightltd.hybridkit.base.GoogleToken
import kotlinx.serialization.json.jsonObject

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class MoreTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun theAccountChoiceShowsBothCountsAndDatesAndSavesThePhoneWorkspace() {
        val w = DebugWorld(scope, signedIn = true)
        runBlocking { w.core.start() }
        Seed.workspace(w.core, "Phone workspace")
        val before = assertNotNull(w.core.workspace.value.record)
        val other = before.copy(id = "00000000-0000-4000-8000-000000000002", name = "Account workspace",
            updatedAt = "2026-11-18T10:00:00.000Z")
        w.account.linkAnswer = LinkOut.Collision("account")
        w.account.other = OtherWorkspace(2, other.updatedAt, other.name)
        w.account.trees["users/uid-other/workspaces/${other.id}"] = CloudTree(StoreJson.encodeToJsonElement(WorkspaceRecord.serializer(), other).jsonObject)
        show(w)
        tap("more-account")
        tap("more-link-google")
        rule.onNodeWithText(S("more.collision")).assertExists()
        rule.onNodeWithText("Phone workspace").assertExists()
        rule.onNodeWithText("Account workspace").assertExists()
        rule.onNodeWithText(S("more.collision_row", "n" to 1, "date" to Format.date(before.updatedAt.take(10))), useUnmergedTree = true).assertExists()
        rule.onNodeWithText(S("more.collision_row", "n" to 2, "date" to Format.date(other.updatedAt.take(10))), useUnmergedTree = true).assertExists()
        tap("more-use-account")
        rule.onNodeWithTag("home-screen").assertExists()
        assertEquals(other, w.core.workspace.value.record)
        assertEquals(1, w.core.olderWorkspaces().single().count)
    }

    @Test fun cancelingSyncLeavesItOff() {
        val w = DebugWorld(scope)
        Seed.workspace(w.core)
        w.core.setSync(false)
        show(w)
        rule.onNodeWithText(S("up.sync_off")).assertExists()
        rule.onNodeWithText(S("more.cloud_off")).assertDoesNotExist()
        rule.onNodeWithTag("more-sync", useUnmergedTree = true).performScrollTo().performClick()
        rule.onNodeWithText(S("more.keep_local"), useUnmergedTree = true).performClick()
        assertFalse(w.core.consent.syncOn)
    }

    private fun show(w: DebugWorld) {
        rule.setContent {
            CompositionLocalProvider(LocalGoogleToken provides { GoogleToken.Token("test") }) {
                DelayDueApp(w.core, Screen.Main(MainTab.More))
            }
        }
    }

    private fun tap(tag: String) {
        rule.onNodeWithTag(tag, useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
    }

}
