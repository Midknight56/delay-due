package com.midknightltd.delaydue.ui

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class AppAssetsTest {
    private val assets get() = ApplicationProvider.getApplicationContext<Context>().assets

    @Test fun theSharedFilesShipInTheApp() {
        for (path in listOf("tables/strings.en.json", "tables/app.json", "schemas/workspace.schema.json", "schemas/job.schema.json")) {
            val text = runCatching { assets.open("shared/$path").bufferedReader().use { it.readText() } }.getOrNull()
            assertNotNull(text, "Missing app asset: shared/$path")
            assertTrue(text.trimStart().startsWith("{"), "Expected JSON in shared/$path")
        }
    }

    @Test fun testFixturesStayOutOfTheApp() {
        assertTrue(runCatching { assets.open("shared/fixtures/sync-payloads/android.json").close() }.isFailure)
    }
}
