package com.midknightltd.delaydue.logic

import kotlinx.serialization.json.*
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import kotlin.test.assertEquals

@RunWith(Parameterized::class)
class DelayDueFixtureTest(
    private val group: String,
    private val name: String,
    private val row: JsonObject,
) {
    companion object {
        private val fixture = TestShared.fixture("logic/delay_due.json")

        @JvmStatic
        @Parameterized.Parameters(name = "{0}: {1}")
        fun cases(): List<Array<Any>> = fixture.filterValues { it is JsonArray }.flatMap { (group, _) ->
            TestShared.cases(fixture, group).map { arrayOf(group, it.getValue("name").jsonPrimitive.content, it) }
        }
    }

    @Test
    fun sharedCase() {
        val input = row.getValue("input")
        val previousReader = Shared.reader
        val previousBytesReader = Shared.bytesReader
        TestShared.install()
        Shared.clear()
        try {
            assertEquals(row.getValue("expected"), runCase(input), name)
        } finally {
            Shared.reader = previousReader
            Shared.bytesReader = previousBytesReader
            Shared.clear()
        }
    }

    private fun runCase(input: JsonElement): JsonElement = when (group) {
        "delay" -> {
            val (scheduled, actual) = input.jsonArray
            delayMinutes(scheduled.jsonPrimitive.content, actual.jsonPrimitive.content)
                ?.let(::JsonPrimitive) ?: JsonNull
        }
        "amount" -> testAmount(JsonObject(fixture.getValue("amountDefaults").jsonObject + input.jsonObject))
        "claimBy" -> claimBy(input.jsonPrimitive.content)?.let {
            buildJsonObject {
                put("date", it.date)
                put("leapDayAdjusted", it.leapDayAdjusted)
            }
        } ?: JsonNull
        "answerDue" -> JsonPrimitive(answerDue(input.jsonObject.text("receivedOn")))
        "quote" -> testQuote(input.jsonObject)
        "compare" -> testCompare(input.jsonObject)
        "letter" -> testLetter(input.jsonObject)
        "ics" -> with(input.jsonObject) {
            JsonPrimitive(remindersIcs(text("caseId"), text("claimBy"), optionalText("answerDue"), text("generatedAt")))
        }
        else -> error("Unknown fixture group: $group")
    }

    private fun testAmount(input: JsonObject): JsonObject {
        val result = amountFor(AmountInput(
            minutes = input.getValue("minutes").jsonPrimitive.longOrNull,
            carrierSize = input.text("carrierSize"),
            toldDaysBefore = input.text("toldDaysBefore"),
            chosenClass = input.optionalText("chosenClass"),
            choseRefund = input.getValue("choseRefund").jsonPrimitive.boolean,
            incidentType = input.text("incidentType"),
        ))
        return buildJsonObject {
            put("amounts", JsonArray(result.amounts.map(::JsonPrimitive)))
            put("section", result.section)
            put("reason", result.reason)
        }
    }

    private fun testQuote(input: JsonObject): JsonObject {
        val read = input.getValue("read").jsonObject
        val quote = read.getValue("quote").jsonPrimitive.takeIf { it.isString }?.content
        val result = checkRead(read.text("class"), quote, input.text("noticeText"))
        return buildJsonObject {
            put("ok", result.ok)
            result.reason?.let { put("reason", it) }
        }
    }

    private fun testCompare(input: JsonObject): JsonObject {
        val device = input.getValue("device").jsonObject
        val cloud = input["cloud"] as? JsonObject
        val result = compareReads(device, cloud) { it.text("class") }
        return buildJsonObject {
            put("status", result.status)
            put("needsPick", result.needsPick)
            when (result) {
                is ReadComparison.Agree -> put("read", result.read)
                is ReadComparison.Differ -> {
                    put("device", result.device)
                    put("cloud", result.cloud)
                }
                is ReadComparison.Pending -> {
                    put("read", result.read)
                    put("message", result.message)
                }
            }
        }
    }

    private fun testLetter(input: JsonObject): JsonObject {
        val draft = (input["draft"] as? JsonObject)?.let { LetterDraft(it.text("subject"), it.text("body")) }
        val slots = input.getValue("slots").jsonObject
        val result = fillLetter(draft, LetterSlots(
            name = slots.optionalText("NAME"),
            booking = slots.optionalText("BOOKING"),
            amount = slots.optionalText("AMOUNT"),
            section = slots.optionalText("SECTION"),
        ))
        return buildJsonObject {
            put("subject", result.subject)
            put("body", result.body)
            put("unfilledSlots", JsonArray(result.unfilledSlots.map(::JsonPrimitive)))
            put("canExport", result.canExport)
        }
    }

    private fun JsonObject.text(key: String): String = getValue(key).jsonPrimitive.content
    private fun JsonObject.optionalText(key: String): String? = get(key)?.jsonPrimitive?.contentOrNull
}
