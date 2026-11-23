package com.midknightltd.delaydue.ui

import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import org.junit.After
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class NameHintTest {
    @Before fun setUp() {
        TestShared.install()
        Shared.clear()
    }

    @After fun tearDown() {
        TestShared.install()
        Shared.clear()
    }

    @Test fun usesTheAppHintWhenSet() {
        assertEquals("My job", nameHint("""{"workspace_name_hint":"My job"}"""))
    }

    @Test fun usesTheShellHintWhenTheAppSetsNone() {
        assertEquals("Studio", nameHint("{}"))
    }

    @Test fun usesTheShellHintWhenTheAppHintIsEmpty() {
        assertEquals("Studio", nameHint("""{"workspace_name_hint":""}"""))
    }

    private fun nameHint(appStrings: String): String {
        val shellReader = Shared.reader
        Shared.reader = { path -> if (path == "tables/strings.domain.en.json") appStrings else shellReader(path) }
        return S.nameHint()
    }
}
