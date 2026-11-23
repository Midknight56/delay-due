package com.midknightltd.delaydue.data


import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class OfflineFirstRunTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theOfflineWorkspaceReachesTheAccountAndAReplayDoesNotDuplicateIt() = runTest {
        val w = DebugWorld(backgroundScope, online = false, signedIn = true)
        w.core.start()
        Seed.workspace(w.core, "Offline workspace")
        assertTrue(w.account.written.isEmpty())
        val pending = w.store.workspace
        w.setOnline(true)
        w.core.onSignal()
        assertEquals(1, w.account.written.size)
        val saved = w.account.written.toMap()
        w.store.workspace = pending
        val restarted = Core(w.env)
        restarted.start()
        assertEquals(saved, w.account.written)
        assertTrue(restarted.workspace.value.unsynced.isEmpty())
    }

}
