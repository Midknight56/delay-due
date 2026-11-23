package com.midknightltd.delaydue.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.data.eventsTable
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** The Privacy row on More opens the hosted policy page (web /privacy, built from PRIVACY.md), as on web. */
@RunWith(RobolectricTestRunner::class)
class PrivacyRowTest {
    @get:Rule val rule = createComposeRule()
    @get:Rule val temp = TemporaryFolder()

    @Before fun setUp() = TestShared.install()

    @Test fun thePrivacyRowOpensTheHostedPolicyPage() {
        val opened = mutableListOf<String>()
        val privacyUrl = Shared.json("tables/app.json").getValue("privacy_url").jsonPrimitive.content
        val w = DebugWorld(CoroutineScope(SupervisorJob() + Dispatchers.Main))
        runBlocking { w.core.start() }
        Seed.workspace(w.core)
        rule.setContent {
            CompositionLocalProvider(LocalUriHandler provides object : UriHandler { override fun openUri(uri: String) { opened += uri } }) {
                DelayDueApp(core = w.core, initialScreen = Screen.Main(MainTab.More))
            }
        }
        rule.waitForIdle()
        rule.onNodeWithTag("more-privacy", useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
        assertEquals(listOf(privacyUrl), opened)
    }

    @Test fun thePolicyThePageIsBuiltFromListsEveryEvent() {
        val root = TestShared.dir.parentFile
        checkEvents(File(root, "android/app/src/main"), File(root, "PRIVACY.md"))
    }

    @Test fun appEventsLoggedInCodeAreInTheTableAndPolicy() {
        val copy = temp.newFolder("app")
        val tables = File(copy, "tables").apply { mkdir() }
        File(TestShared.dir, "tables/events.json").copyTo(File(tables, "events.json"))
        File(tables, "events.domain.json").writeText("""{"app_shift_saved":{}}""")
        val source = File(copy, "src").apply { mkdir() }
        File(source, "Shift.kt").writeText("""fun saveShift() { telemetry.log("app_shift_saved") }""")
        val policy = File(TestShared.dir.parentFile, "PRIVACY.md").copyTo(File(copy, "PRIVACY.md"))
        policy.appendText("\n- `app_shift_saved` carries no values.\n")
        val reader = Shared.reader
        try {
            Shared.reader = { path -> File(copy, path).readText() }
            Shared.clear()
            checkEvents(source, policy)
        } finally {
            Shared.reader = reader
            Shared.clear()
        }
    }

    private fun checkEvents(source: File, policyFile: File) {
        val policy = policyFile.readText()
        val events = eventsTable().keys
        val calls = Regex("""\btelemetry\.log\(\s*"([a-z0-9_]+)"""")
        val logged = source.walkTopDown().filter { it.isFile && it.extension == "kt" }
            .flatMap { file -> calls.findAll(file.readText()).map { it.groupValues[1] } }.toSortedSet()
        assertTrue(logged.isNotEmpty(), "No event names found in $source")
        assertEquals(emptySet(), logged - events, "Logged events missing from the table")
        assertEquals(emptyList(), events.filter { !policy.contains("`$it`") })
    }

    @Test fun thePolicyDescribesTheAllowedFeatureNames() {
        val policy = File(TestShared.dir.parentFile, "PRIVACY.md").readText(Charsets.UTF_8)
        val events = Shared.json("tables/events.json")
        val featureEvents = events.filterValues { "feature" in it.jsonObject }
        assertEquals(6, featureEvents.size)
        for ((name, spec) in featureEvents) {
            assertEquals(JsonPrimitive("feature"), spec.jsonObject.getValue("feature"), name)
            assertTrue(policy.contains("- `$name` carries feature (a feature name of this app)"), name)
        }
    }
}
