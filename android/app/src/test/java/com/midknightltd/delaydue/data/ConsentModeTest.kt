package com.midknightltd.delaydue.data

import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.preview.Decision

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class ConsentModeTest {
    @Before fun setUp() = TestShared.install()

    @Test fun registeringFeaturesDoesNotBuildTheCloudRouteBeforeExplicitSend() = runTest {
        val w = DebugWorld(backgroundScope)
        w.core.start()
        for (feature in AppFeatures) {
            assertEquals(feature, w.core.router.feature(feature.id))
        }
        w.core.answerEligibility(true, "US")
        w.core.setCloudHelp(true)
        val call = async { w.core.tryCloud("A test sentence.") }
        runCurrent()
        assertTrue(w.core.router.builtSpecs().isEmpty())
        assertNotNull(w.core.sheetFlow.value).answer.complete(Decision.SEND)
        call.await()
        assertEquals(listOf(Mode.ONLY_IN_CLOUD), w.core.router.builtSpecs().map { it.mode })
    }

}
