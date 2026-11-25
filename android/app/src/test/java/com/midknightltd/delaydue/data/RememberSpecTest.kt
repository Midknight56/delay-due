package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

// The build spec names no "do not ask again" for any feature, and F4 (second reader) is queued: a standing yes would
// let a queued job send without the sheet. So every feature asks each time.
@RunWith(RobolectricTestRunner::class)
class RememberSpecTest {
    @BeforeTest fun setup() = TestShared.install()

    @Test fun everyFeatureAsksEachTime() = runTest {
        val core = DebugWorld(backgroundScope).core
        val allowed = listOf(NOTICE_REASON, SECOND_READER, TARIFF_FEATURE, LETTER_FEATURE, MODEL_TEST).filter { core.whatGoesUp.canRemember(it) }
        assertEquals(emptyList(), allowed)
    }
}
