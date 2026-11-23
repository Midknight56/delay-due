package com.midknightltd.delaydue.ui

import com.midknightltd.delaydue.data.renameWorkspace
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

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
class ConflictSheetTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun theAccountChoiceReplacesTheLocalVersionAndClosesTheSheet() {
        val w = DebugWorld(scope, signedIn = true)
        runBlocking {
            w.core.start()
            Seed.workspace(w.core)
            w.core.syncNow()
            val path = w.account.written.keys.single()
            val record = w.account.written.getValue(path)
            w.account.written[path] = JsonObject(record + mapOf("name" to JsonPrimitive("Account workspace"), "revision" to JsonPrimitive(2)))
            w.core.renameWorkspace("Edited workspace")
            w.core.syncNow()
        }
        rule.setContent { DelayDueApp(w.core) }
        rule.onNodeWithTag("conflict-sheet").assertExists()
        rule.onNodeWithTag("conflict-name").assertTextEquals("Edited workspace")
        rule.onNodeWithTag("conflict-theirs").performClick()
        rule.onNodeWithTag("conflict-sheet").assertDoesNotExist()
        assertEquals("Account workspace", w.core.workspace.value.record?.name)
    }

}
