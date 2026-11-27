package com.midknightltd.delaydue.data

import android.graphics.Bitmap
import com.midknightltd.delaydue.debug.DebugWorld
import com.midknightltd.delaydue.debug.FakeDeviceControl
import com.midknightltd.delaydue.logic.TestShared
import com.midknightltd.delaydue.ui.Seed
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import kotlin.test.*

@RunWith(ParameterizedRobolectricTestRunner::class)
class PhoneReplayBankTest(private val id: String, private val fixture: String) {
    companion object {
        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun entries(): List<Array<String>> = Json.parseToJsonElement(
            TestShared.dir.resolve("fixtures/phone-replay-bank.json").readText(Charsets.UTF_8),
        ).jsonArray.map {
            val row = it.jsonObject
            arrayOf(row.getValue("id").jsonPrimitive.content, row.toString())
        }
    }

    @BeforeTest fun setup() = TestShared.install()

    @Test fun replaysThePhoneAnswer() = runTest {
        val row = Json.parseToJsonElement(fixture).jsonObject
        val feature = row.caseField("read")
        val input = row.caseField("input")
        val replies = when (val raw = row.getValue("raw")) {
            JsonNull -> emptyList()
            is JsonArray -> raw.map { it.jsonPrimitive.content }
            else -> listOf(raw.jsonPrimitive.content)
        }
        val world = DebugWorld(backgroundScope, online = false, signedIn = true,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE), world = FakeWorld(deviceAvailable = true),
            // The app may retry. When the receipt ends, repeat its last recorded answer.
            answers = replies.mapIndexed { index, text ->
                FakeAnswer(feature, text = text, times = if (index == replies.lastIndex) 0 else 1)
            },
        )
        val core = world.core
        core.start()

        val shown = when (feature) {
            BOOKING_PASTE -> {
                var omitted = emptyList<String>()
                var timedOut = false
                val fields = core.readBooking(input, onTimeout = { timedOut = true }, onOmitted = { omitted = it })
                buildJsonObject {
                    put("fields", if (timedOut) JsonPrimitive("timeout") else fields ?: JsonNull)
                    put("omitted", JsonArray(omitted.map(::JsonPrimitive)))
                }
            }
            NOTICE_REASON -> {
                Seed.workspace(core)
                val workspace = assertNotNull(core.workspace.value.record).id
                val caseId = assertNotNull(core.createCase(workspace))
                val context = row.getValue("caseContext").jsonObject
                assertNotNull(core.updateCase(workspace, caseId) { JsonObject(it + context) })
                assertTrue(core.confirmNotice(workspace, caseId, input))
                val saved = core.workspace.value.domainRecords.getValue("cases/$caseId")
                val reason = saved.caseRead("device_read")?.let {
                    JsonObject(it.filterKeys { key -> key == "class" || key == "quote" })
                }
                buildJsonObject {
                    put("notice", saved.getValue("notice_text"))
                    put("reason", reason ?: JsonNull)
                }
            }
            NOTICE_PHOTO -> {
                // The answer is scripted, so the model only needs a valid bitmap.
                val bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
                try {
                    core.readNoticePhoto(bitmap)?.let(::JsonPrimitive) ?: JsonNull
                } finally {
                    bitmap.recycle()
                }
            }
            else -> error("Unknown read: $feature")
        }

        val calls = world.engine.calls
        assertTrue(calls.size >= replies.size, id)
        if (replies.isEmpty()) assertTrue(calls.isEmpty(), id)
        assertTrue(calls.all { it.spec.feature == feature && it.spec.mode == Mode.ONLY_ON_DEVICE }, id)
        assertEquals(row.getValue("shown").jsonObject.getValue("android"), shown, id)
    }
}
