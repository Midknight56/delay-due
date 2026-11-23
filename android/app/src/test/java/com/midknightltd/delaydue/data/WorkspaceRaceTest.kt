package com.midknightltd.delaydue.data

import kotlinx.serialization.json.jsonPrimitive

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
class WorkspaceRaceTest {
    @Before fun setUp() = TestShared.install()

    @Test fun anEditDuringTheSyncWriteIsKeptAndSent() = runTest {
        val w = DebugWorld(backgroundScope, signedIn = true)
        w.core.start()
        w.core.setSync(false)
        Seed.workspace(w.core, "Before")
        var edit: Thread? = null
        w.store.onSave = { next ->
            if (edit == null && next.unsynced.isEmpty()) {
                edit = Thread { w.core.renameWorkspace("Saved meanwhile") }.also { it.start() }
            }
        }
        w.core.setSync(true)
        w.core.syncNow()
        assertNotNull(edit).join(5000)
        w.store.onSave = null
        w.core.syncNow()
        assertEquals("Saved meanwhile", w.core.workspace.value.record?.name)
        assertEquals("Saved meanwhile", w.store.workspace.record?.name)
        assertEquals("Saved meanwhile", w.account.written.values.single().getValue("name").jsonPrimitive.content)
    }

}
