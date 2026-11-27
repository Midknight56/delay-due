package com.midknightltd.delaydue.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.Workspace
import com.midknightltd.delaydue.data.WrittenLetter
import com.midknightltd.delaydue.data.letterHasNoAmount
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.caseText
import com.midknightltd.delaydue.data.caseVerdict
import com.midknightltd.delaydue.data.evidence
import com.midknightltd.delaydue.data.requestSecond
import com.midknightltd.delaydue.data.cannotReadHere
import com.midknightltd.delaydue.data.cannotReadKey
import com.midknightltd.delaydue.data.writeLetter
import kotlinx.coroutines.launch

enum class CaseSection(val word: String) {
    Flight("case.flight"),
    Words("case.words"),
    Verdict("case.verdict"),
    Evidence("case.evidence"),
    Letter("case.letter"),
    Reminders("case.reminders"),
}

@Composable
fun CaseScreen(core: Core, workspace: Workspace, screen: Screen.Case, nav: NavState) {
    val record = workspace.domainRecords["cases/${screen.id}"]
    val workspaceId = workspace.record?.id
    val events = workspace.evidence(screen.id)
    val sheet = screen.sheet
    val preview by core.sheetFlow.collectAsState()
    val scope = rememberCoroutineScope()
    var requesting by remember { mutableStateOf(false) }
    var written by remember(workspaceId, workspace.ownerUid, screen.id) { mutableStateOf<WrittenLetter?>(null) }
    var writing by remember(workspaceId, workspace.ownerUid, screen.id) { mutableStateOf(false) }
    val open = record != null && sheet != null && workspaceId != null && preview == null
    if (!open) ScreenFrame(title = S("case.title"), onBack = { nav.back() }, modifier = Modifier.testTag("case-screen")) {
        if (record == null) {
            Text(S("case.missing"), style = Type.body)
        } else {
            val verdict = caseVerdict(record)
            val hasNotice = record.caseField("notice_text").isNotEmpty()
            val verdictStatus = verdictMissingLine(record) ?: verdictAmount(verdict) ?: when {
                verdict.comparison == "differ" -> S("verdict.differ")
                verdict.reason == "not_stated" -> S("verdict.no_reason")
                verdict.reason != null -> S("verdict.flight_needed")
                hasNotice -> S(if (core.cannotReadHere()) core.cannotReadKey() else "verdict.cannot_tell")
                else -> null
            }
            val sent = record.caseText("sent_on")
            val letterLine = written?.takeIf { sent == null && !record.letterHasNoAmount() }?.let { writtenLetterLine(record, it) }
            val sections = CaseSection.entries
            ListCard {
            for ((index, section) in sections.withIndex()) {
                val status = when (section) {
                    CaseSection.Flight -> record.caseText("flight_no")
                    CaseSection.Words -> if (hasNotice) S("words.saved") else null
                    CaseSection.Verdict -> verdictStatus
                    CaseSection.Evidence -> evidenceSummary(events.size)
                    CaseSection.Reminders -> reminderSummary(record, core.today())
                    CaseSection.Letter -> sent?.let { S("reminders.sent_on") + " " + displayDay(it) }
                        ?: (if (record.letterHasNoAmount()) verdictAmount(verdict) else letterLine?.first)
                }
                // Each step's mark: done (a tick), waiting (the verdict needs a fact first) or not started (an empty ring).
                val mark = when (section) {
                    CaseSection.Flight -> if (record.caseText("flight_no") != null) StepMark.Done else StepMark.Todo
                    CaseSection.Words -> if (hasNotice) StepMark.Done else StepMark.Todo
                    CaseSection.Verdict -> if (verdictMissingLine(record) != null) StepMark.Wait
                        else if (verdictAmount(verdict) != null) StepMark.Done else StepMark.Todo
                    CaseSection.Evidence -> if (events.isNotEmpty()) StepMark.Done else StepMark.Todo
                    CaseSection.Letter -> when {
                        sent != null || letterLine?.second == true -> StepMark.Done
                        letterLine != null -> StepMark.Wait
                        else -> StepMark.Todo
                    }
                    CaseSection.Reminders -> if (status != S("reminders.none")) StepMark.Done else StepMark.Todo
                }
                StepRow(S(section.word), status ?: S("case.empty"), mark, first = index == 0, last = index == sections.lastIndex,
                    onClick = { nav.to(screen.copy(sheet = section)) }, modifier = Modifier.testTag("case-block"))
            }
            }
        }
    }
    // A case part opens as its own full screen, as on the board: its name as the title, Close in header row 1
    // beside the signal and sync chips, and the whole part in one scroll.
    if (open && record != null && sheet != null && workspaceId != null) {
        // A task screen: no tab bar; the part's next step (Save flight, Confirm and read, Share) is pinned at the bottom.
        val pin = remember(sheet) { PinSlot() }
        ScreenFrame(title = S(sheet.word), modifier = Modifier.testTag("case-sheet"), onClose = { nav.back() }, task = true,
            bottom = pin.content?.let { step -> { step() } }) {
                CompositionLocalProvider(LocalPin provides pin) {
                Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) {
                    when (sheet) {
                        CaseSection.Flight -> FlightSheet(core, workspaceId, record) { nav.back() }
                        CaseSection.Words -> WordsSheet(core, workspaceId, record) { nav.replaceCaseSheet(screen.copy(sheet = CaseSection.Verdict)) }
                        CaseSection.Verdict -> VerdictSheet(core, workspaceId, record) {
                            if (!requesting) {
                                requesting = true
                                scope.launch {
                                    try { core.requestSecond(workspaceId, record) } finally { requesting = false }
                                }
                            }
                        }
                        CaseSection.Evidence -> EvidenceContents(core, workspaceId, screen.id, events)
                        CaseSection.Reminders -> ReminderContents(core, workspaceId, record)
                        CaseSection.Letter -> LetterContents(core, workspaceId, record, written, writing,
                            saveEdit = { edit -> written = written?.copy(edited = edit) },
                            open = { nav.replaceCaseSheet(screen.copy(sheet = it)) }, write = {
                                if (!writing) {
                                    writing = true
                                    written = null
                                    scope.launch {
                                        try { written = core.writeLetter(workspaceId, record) } finally { writing = false }
                                    }
                                }
                            })
                    }
                }
                }
        }
    }
}

@Composable
internal fun CaseCard(
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    val shape = RoundedCornerShape(Tokens.corner)
    Column(
        modifier.fillMaxWidth().heightIn(min = Tokens.buttonHeight).clip(shape)
            .background(Tokens.p.surface).border(Tokens.hairline, Tokens.p.line, shape)
            .clickable(role = Role.Button, onClick = onClick).padding(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(Tokens.inner),
    ) { content() }
}
