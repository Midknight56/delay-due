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
class RestoreTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theCopyRoundTripsAndOpeningAnOlderWorkspaceSavesTheCurrentOne() = runTest {
        val w = DebugWorld(backgroundScope, online = false)
        w.core.start()
        Seed.workspace(w.core, "First")
        val copy = w.core.copyArchive()
        assertTrue(w.core.deleteMyData(false))
        Seed.workspace(w.core, "Current")
        val ready = assertIs<RestoreOut.Ready>(w.core.restoreCopy(copy.size.toLong()) { copy.inputStream() })
        assertTrue(w.core.openOlderWorkspace(ready.name))
        assertEquals("First", w.core.workspace.value.record?.name)
        assertEquals(1, w.core.olderWorkspaces().single().count)
        val older = w.core.olderWorkspaces().single()
        assertTrue(w.core.openOlderWorkspace(older.key))
        assertEquals("Current", w.core.workspace.value.record?.name)
    }

    @Test fun malformedAndOverlargeCopiesLeaveTheWorkspaceAndArchiveAlone() = runTest {
        val w = DebugWorld(backgroundScope, online = false)
        Seed.workspace(w.core, "Current")
        val b = """{"record":{"id":"../outside"}}""".toByteArray()
        assertIs<RestoreOut.Bad>(w.core.restoreCopy(b.size.toLong()) { b.inputStream() })
        assertIs<RestoreOut.TooBig>(w.core.restoreCopy(Long.MAX_VALUE) { error("Overlarge copy was opened") })
        assertEquals("Current", w.core.workspace.value.record?.name)
        assertTrue(w.core.olderWorkspaces().isEmpty())
    }

}
