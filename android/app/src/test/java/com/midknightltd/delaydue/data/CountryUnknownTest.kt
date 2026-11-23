package com.midknightltd.delaydue.data


import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlinx.coroutines.test.runTest
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class CountryUnknownTest {
    @Before fun setUp() = TestShared.install()

    @Test fun anUnknownCountryClosesTheCloudBeforeThePreviewOrSend() = runTest {
        val w = DebugWorld(backgroundScope)
        w.core.start()
        w.core.answerEligibility(true, null)
        w.core.setCloudHelp(true)
        assertFalse(w.core.cloudOpen())
        assertNull(w.core.tryCloud("A test sentence."))
        assertNull(w.core.sheetFlow.value)
        assertTrue(w.engine.calls.isEmpty())
        w.core.answerEligibility(true, "US")
        w.core.setCloudHelp(true)
        assertTrue(w.core.cloudOpen(), "Known allowed country as a control")
    }

}
