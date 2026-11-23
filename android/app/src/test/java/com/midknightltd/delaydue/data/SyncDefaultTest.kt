package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * As web (web/src/ai/consent.ts: a new consent has sync_on true): a new workspace syncs to the person's own account, which
 * the tour promises ("Your workspace is saved to your account."). Turning it off stays in More.
 */
@RunWith(RobolectricTestRunner::class)
class SyncDefaultTest {
    @BeforeTest fun setUp() = TestShared.install()

    @Test fun aNewWorkspaceSyncsToTheAccount() = runTest {
        val scope = CoroutineScope(coroutineContext + SupervisorJob())
        val w = DebugWorld(scope, signedIn = true)
        try {
            w.core.start()
            assertTrue(w.core.consent.syncOn, "a new install has Sync my data on, as web")
            assertEquals(true, w.core.privateData.value.consent?.syncOn, "the saved record the screens read says on too")
            Seed.workspace(w.core, "Example workspace")
            w.core.syncNow()
            assertEquals(emptySet(), w.core.workspace.value.unsynced.map { it.substringBefore("/") + " " + (w.core.syncProblems.value[it] ?: "") }.toSet(), "the rows reach the account")
            assertEquals("All synced", w.core.syncWords)
            assertTrue(w.account.written.keys.any { it.endsWith("/workspaces/${w.core.workspace.value.record!!.id}") }, "the workspace reaches the account")
        } finally { scope.cancel() }
    }

    @Test fun offStaysOff() = runTest {
        val scope = CoroutineScope(coroutineContext + SupervisorJob())
        val w = DebugWorld(scope)
        try {
            w.core.start()
            w.core.setSync(false)
            Seed.workspace(w.core, "Example workspace")
            assertEquals("Saved here", w.core.syncWords)
            assertTrue(w.core.waitingCount > 0, "with sync off nothing is sent")
        } finally { scope.cancel() }
    }
}
