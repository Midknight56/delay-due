package com.midknightltd.delaydue.ui

import com.midknightltd.delaydue.data.LETTER_FEATURE
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class UpRequestTextTest {
    @Before fun install() = TestShared.install()

    @Test fun missingFactsBlockShowsOriginalText() {
        val text = "Write a short claim letter for a delayed flight."
        assertEquals(text, upRequestText(LETTER_FEATURE, text))
    }

    @Test fun readableFactsBlockShowsPlainRows() {
        val text = "Write a short claim letter. Use only these facts: {\"flight_no\":\"ZZ123\"}. Keep the slots {{BOOKING}}."
        val shown = upRequestText(LETTER_FEATURE, text)
        assertTrue(shown.contains(S("up.claim_flight") + ": ZZ123"))
        assertTrue(!shown.contains("Use only these facts"))
    }

    @Test fun unreadableFactsBlockShowsUnavailable() {
        val text = "Write a short claim letter. Use only these facts: {bad json}. Keep the slots {{BOOKING}}."
        assertEquals(S("up.claim_unavailable"), upRequestText(LETTER_FEATURE, text))
    }
}
