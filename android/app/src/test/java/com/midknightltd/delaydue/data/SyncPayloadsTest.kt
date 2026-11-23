package com.midknightltd.delaydue.data

import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class SyncPayloadsTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theSerializedWritesMatchTheSharedAndroidFixture() = runTest {
        val fixture = TestShared.fixture("sync-payloads/android.json")
        val saves = TestShared.cases(fixture, "writes").take(2)
        val w = DebugWorld(backgroundScope, online = false)
        for (entry in saves) {
            val expected = TestShared.workspaceFixture(entry.getValue("data").jsonObject)
            val record = StoreJson.decodeFromJsonElement(WorkspaceRecord.serializer(), expected)
            assertTrue(w.core.replaceWorkspace(Workspace(record = record, unsynced = setOf("workspace"))))
            val actual = assertIs<Core.CloudRecord.Ok>(w.core.cloudRecord("{uid}", "workspace"))
            assertEquals(entry.getValue("path").jsonPrimitive.content, actual.path)
            assertEquals(expected, actual.data)
        }
    }

}
