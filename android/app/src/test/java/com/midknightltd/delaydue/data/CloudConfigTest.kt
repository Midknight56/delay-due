package com.midknightltd.delaydue.data

import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.logic.Shared
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.hybridkit.ai.FirebaseEngine
import com.midknightltd.hybridkit.ai.InstanceSpec
import com.midknightltd.hybridkit.core.DeviceOption
import com.midknightltd.hybridkit.core.Mode
import kotlinx.coroutines.test.runTest
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals

// Every answer schema reaches the cloud as a schema. The engine builds this config for every call, device ones too:
// on 25 Nov 2026 f5_cards' page (anyOf with null) threw there, so the tariff cards failed before any answer.
@RunWith(RobolectricTestRunner::class)
class CloudConfigTest {
    @BeforeTest fun setup() = TestShared.install()

    @Test fun everyAnswerSchemaBuildsItsCloudSchema() = runTest {
        val core = DebugWorld(backgroundScope).core
        val schemas = listOf(TARIFF_FEATURE, LETTER_FEATURE).associateWith { core.router.feature(it).answerSchema!! } +
            (SECOND_READER to Shared.text("schemas/ai/f1b_reason.schema.json"))
        val missing = schemas.mapNotNull { (id, schema) ->
            val spec = InstanceSpec(id, Mode.ONLY_IN_CLOUD, "cloud-model", DeviceOption.STABLE, answerSchema = schema)
            val built = runCatching { FirebaseEngine.cloudConfig(spec).toBuilder().responseJsonSchema }
            if (built.getOrNull() == null) "$id: ${built.exceptionOrNull()?.message ?: "no cloud schema"}" else null
        }
        assertEquals(emptyList(), missing)
    }
}
