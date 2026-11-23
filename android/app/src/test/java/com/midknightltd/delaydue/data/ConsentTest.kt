package com.midknightltd.delaydue.data

import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.fake.FakeAnswer

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class ConsentTest {
    @Before fun setUp() = TestShared.install()

    @Test fun closingThePreviewSendsNothingAndTheNextTryStillAsks() = runTest {
        val w = DebugWorld(backgroundScope, answers = listOf(FakeAnswer("model_test", text = "A reply.")))
        w.core.start()
        w.core.answerEligibility(true, "US")
        w.core.setCloudHelp(true)
        val first = async { w.core.tryCloud("A test sentence.") }
        runCurrent()
        val preview = assertNotNull(w.core.sheetFlow.value)
        assertTrue(w.engine.calls.isEmpty())
        preview.answer.complete(Decision.NOT_NOW)
        assertNull(first.await())
        assertTrue(w.engine.calls.isEmpty())
        val second = async { w.core.tryCloud("A test sentence.") }
        runCurrent()
        assertNotNull(w.core.sheetFlow.value).answer.complete(Decision.SEND)
        assertNotNull(second.await())
        assertEquals(1, w.engine.calls.size)
    }

}
