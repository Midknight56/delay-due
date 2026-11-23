package com.midknightltd.delaydue.ui

import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.addEvidence
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.evidencePhoto
import com.midknightltd.delaydue.data.readLocalFile
import com.midknightltd.delaydue.logic.parseDay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

internal fun displayDay(day: String): String =
    parseDay(day)?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)) ?: day

internal fun evidenceSummary(count: Int) = when (count) {
    0 -> S("evidence.empty")
    1 -> S("evidence.one")
    else -> S("evidence.many", "n" to count.toString())
}

private fun decodeEvidence(bytes: ByteArray): ImageBitmap? {
    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
    val options = BitmapFactory.Options()
    options.inSampleSize = 1
    while (maxOf(bounds.outWidth, bounds.outHeight) / options.inSampleSize > 1600) options.inSampleSize *= 2
    return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.asImageBitmap()
}

@Composable
private fun EvidenceEntry(core: Core, event: JsonObject) {
    CardBox(modifier = Modifier.testTag("evidence-entry").semantics(mergeDescendants = true) {}) {
        Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            Text(displayDay(event.caseField("at").take(10)), style = Type.small)
            val note = event.caseField("text")
            if (note.isNotEmpty()) Text(note, style = Type.body)
            if (event.caseField("kind") == "photo") {
                val result by produceState<Pair<Boolean, ImageBitmap?>>(false to null, event) {
                    value = true to withContext(Dispatchers.IO) { core.evidencePhoto(event)?.let(::decodeEvidence) }
                }
                val (loaded, image) = result
                if (image != null) Image(image, S("evidence.photo"), Modifier.heightIn(max = 240.dp))
                else if (loaded) Text(S("evidence.other_device"), style = Type.small)
            }
        }
    }
}

@Composable
internal fun EvidenceContents(core: Core, workspaceId: String, caseId: String, events: List<JsonObject>) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var day by remember { mutableStateOf(core.today()) }
    var note by remember { mutableStateOf("") }
    var photo by remember { mutableStateOf<ByteArray?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        if (uri != null && !busy) {
            busy = true
            scope.launch {
                try {
                    photo = withContext(Dispatchers.IO) {
                        runCatching {
                            context.contentResolver.openInputStream(uri)?.use { readLocalFile(it) }
                                ?.takeIf { decodeEvidence(it) != null }
                        }.getOrNull()
                    }
                    error = if (photo == null) "evidence.photo_failed" else null
                } finally { busy = false }
            }
        }
    }
    fun save(image: ByteArray?) {
        if (busy) return
        busy = true
        scope.launch {
            try {
                val saved = withContext(Dispatchers.IO) { core.addEvidence(workspaceId, caseId, day, note, image) }
                error = if (saved) null else "evidence.save_failed"
                if (saved) { note = ""; photo = null }
            } finally { busy = false }
        }
    }
    DateEntry("evidence.date", "evidence-date", day, enabled = !busy) { day = it }
    OutlinedTextField(
        value = note, onValueChange = { note = it.take(2000) }, label = { Text(S("evidence.note")) }, enabled = !busy,
        textStyle = Type.body, colors = caseInputColors(), modifier = Modifier.fillMaxWidth().testTag("evidence-note"),
    )
    ActionButton(S("evidence.add_note"), enabled = !busy && photo == null && parseDay(day) != null && note.isNotBlank(),
        onClick = { save(null) })
    ActionButton(S("evidence.add_photo"), enabled = !busy, onClick = { picker.launch("image/*") })
    photo?.let { image ->
        ActionButton(S("evidence.save_photo"), enabled = !busy && parseDay(day) != null, onClick = { save(image) })
    }
    error?.let { ErrorLine(S(it)) }
    if (events.isEmpty()) Text(S("evidence.empty"), style = Type.small)
    else events.forEach { event -> androidx.compose.runtime.key(event.caseField("id")) { EvidenceEntry(core, event) } }
}
