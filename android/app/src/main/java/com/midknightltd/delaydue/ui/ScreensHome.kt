package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.cases
import com.midknightltd.delaydue.data.createCase
import com.midknightltd.delaydue.data.daysLeft
import com.midknightltd.delaydue.data.caseText
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.serialization.json.JsonObject

private val caseDay = DateTimeFormatter.ofPattern("MMM d, uuuu", Locale.ENGLISH)

@Composable
fun HomeScreen(core: Core, nav: NavState) {
    val loadProblem by core.loadProblem.collectAsState()
    val workspace by core.workspace.collectAsState()
    val workspaceId = workspace.record?.id
    var failed by rememberSaveable(workspaceId) { mutableStateOf(false) }
    val done = nav.showDoneCases
    ScreenFrame(title = S("cases.title"), modifier = Modifier.testTag("home-screen")) {
        if (loadProblem != null) {
            ErrorLine(S("err.load"))
            ActionButton(text = S("common.retry"), primary = true, onClick = { core.reload() })
        } else {
            ActionButton(text = S("cases.new"), enabled = workspaceId != null, icon = "add", onClick = {
                val id = workspaceId?.let(core::createCase)
                failed = id == null
                if (id != null) {
                    nav.showDoneCases = false
                    nav.to(Screen.Case(id))
                }
            })
            if (failed) ErrorLine(S("cases.save_failed"))
            Segmented(
                label = S("cases.filter"),
                options = listOf(false to S("cases.open"), true to S("cases.done")),
                selected = done,
                onSelect = { nav.showDoneCases = it },
            )
            val rows = workspace.cases().filter { (it.caseField("state") == "answered") == done }
            if (rows.isEmpty()) {
                CardBox {
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                        EmptyTicket()
                        Text(S(if (done) "cases.empty_done" else "cases.empty_open"), style = Type.body)
                    }
                }
            } else {
                for (record in rows) {
                    CaseRow(record, core.env.today()) { nav.to(Screen.Case(record.caseField("id"))) }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CaseRow(record: JsonObject, today: String, open: () -> Unit) {
    val flight = record.caseText("flight_no")
    val date = record.caseText("incident_date")?.let { LocalDate.parse(it).format(caseDay) }
    val state = record.caseField("state")
    val answered = state == "answered"
    PassCard(modifier = Modifier.testTag("case-row"), onClick = open, top = {
        // The state chip sits beside the flight, or under it when large text leaves no room; a word never breaks.
        FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween,
            verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            Column {
                Text(flight ?: S("cases.no_flight"), style = if (flight == null) Type.bodyBold else Type.flight)
                Text(date ?: S("cases.no_date"), style = if (date == null) Type.small else Type.money)
            }
            ChipView(S("cases.state_$state"), if (answered) ChipKind.Device else ChipKind.Plain, icon = if (answered) "check" else null)
        }
    }, stub = {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap), verticalAlignment = Alignment.CenterVertically) {
            Text(daysLeft(record, today)?.let { count -> if (count < 0) S("cases.claim_passed") else S("cases.days_left", "count" to count) } ?: "",
                style = Type.smallBold.copy(color = Tokens.p.text), modifier = Modifier.weight(1f))
            AppIcon("chevron_right", tint = Tokens.p.secondText)
        }
    })
}

@Composable
private fun EmptyTicket() {
    val p = Tokens.p
    Canvas(Modifier.size(width = 128.dp, height = 72.dp).testTag("cases-empty-art")) {
        val corner = CornerRadius(12.dp.toPx())
        val edge = 2.dp.toPx()
        drawRoundRect(p.raised, cornerRadius = corner)
        drawRoundRect(p.line, cornerRadius = corner, style = Stroke(edge))
        val tear = size.width * 0.78f
        drawLine(p.line, Offset(tear, edge), Offset(tear, size.height - edge), strokeWidth = edge,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
        val clock = Offset(tear / 2, center.y)
        drawCircle(p.accent, radius = 17.dp.toPx(), center = clock, style = Stroke(3.dp.toPx()))
        drawLine(p.line, clock, clock - Offset(0f, 10.dp.toPx()), strokeWidth = edge)
        drawLine(p.line, clock, clock + Offset(9.dp.toPx(), 0f), strokeWidth = edge)
    }
}
