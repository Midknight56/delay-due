package com.midknightltd.delaydue.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import com.midknightltd.hybridkit.gate.GateState

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.TestShared
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class ModelBannerTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun theProgressBarAppearsOnlyWhileDownloading() {
        var gate by mutableStateOf<GateState>(GateState.Missing)
        rule.setContent { ModelBar(gate) }
        rule.onNodeWithTag("model-bar").assertDoesNotExist()
        rule.runOnIdle { gate = GateState.Downloading(com.midknightltd.hybridkit.core.DeviceOption.PREVIEW, 60, 100) }
        rule.onNodeWithTag("model-bar").assertTextEquals(S("gate.bar", "pct" to 60))
        rule.runOnIdle { gate = GateState.Ready(com.midknightltd.hybridkit.core.DeviceOption.PREVIEW, null) }
        rule.onNodeWithTag("model-bar").assertDoesNotExist()
    }

    @Test fun theOptionalModelCardKeepsBothWaysForwardUsable() {
        var cloud by mutableStateOf(false)
        var typed = false
        var sent = false
        rule.setContent { ModelMissingCard(GateState.Missing, cloud, { typed = true }, { sent = true }) }
        rule.onNodeWithTag("model-type").performClick()
        rule.onNodeWithTag("model-cloud").assertDoesNotExist()
        rule.runOnIdle { cloud = true }
        rule.onNodeWithTag("model-cloud").performClick()
        assertTrue(typed && sent)
    }

}
