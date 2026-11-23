package com.midknightltd.delaydue.logic

import com.midknightltd.delaydue.data.WorkspaceRecord
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertTrue
import kotlinx.serialization.json.JsonPrimitive

class WorkspaceFieldsTest {
    @get:Rule val folder = TemporaryFolder()
    private val sample get() = folder.root.resolve("workspace_fields.sample.json")

    @Test fun missingSampleGivesEmptyFields() {
        assertTrue(TestShared.workspaceFields(sample).isEmpty())
    }

    @Test fun sampleFieldReachesTheRecord() {
        sample.writeText("""{"currency":"USD"}""")
        val record = WorkspaceRecord(
            "00000000-0000-4000-8000-000000000001", name = "Example workspace",
            createdAt = "2026-11-17T20:00:00.000Z", updatedAt = "2026-11-17T20:00:00.000Z",
            domainFields = TestShared.workspaceFields(sample),
        )
        assertEquals(JsonPrimitive("USD"), record.domainFields["currency"])
    }

    @Test fun sampleCannotReplaceAShellField() {
        sample.writeText("""{"name":"Duplicate"}""")
        val error = assertFailsWith<IllegalArgumentException> { TestShared.workspaceFields(sample) }
        assertTrue(error.message.orEmpty().contains("name"))
    }
}
