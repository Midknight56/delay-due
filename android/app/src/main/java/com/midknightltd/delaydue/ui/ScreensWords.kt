package com.midknightltd.delaydue.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.content.TransferableContent
import androidx.compose.foundation.content.contentReceiver
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import com.midknightltd.hybridkit.gate.GateState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import com.midknightltd.delaydue.data.Core
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.confirmNotice
import com.midknightltd.delaydue.data.readNoticePhoto
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonObject

@OptIn(ExperimentalLayoutApi::class, ExperimentalFoundationApi::class)
@Composable
internal fun WordsSheet(core: Core, workspace: String, record: JsonObject, showVerdict: () -> Unit) {
    val previous = record.caseField("notice_text")
    val words = rememberTextFieldState(previous)
    var photoText by rememberSaveable { mutableStateOf<String?>(null) }
    var photoWords by rememberSaveable { mutableStateOf<String?>(null) }
    val photoDigits = remember(photoText) { noticePhotoDigitWords(photoText) }
    var busy by remember { mutableStateOf(false) }
    var noModel by rememberSaveable { mutableStateOf(false) }
    var message by rememberSaveable { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    val gate by core.gate.state.collectAsState()
    val context = LocalContext.current
    fun applyPhotoWords(text: String) {
        words.setTextAndPlaceCursorAtEnd(text)
        photoText = noticePhotoAfter(photoText, NoticeWordsChange.Photo, text)
        photoWords = null
    }
    LaunchedEffect(words) {
        snapshotFlow { words.text.isBlank() }.collect { blank ->
            if (blank) photoText = noticePhotoAfter(photoText, NoticeWordsChange.Edit)
        }
    }
    val photo = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            busy = true
            photoWords = null
            message = ""
            scope.launch {
                val bitmap: Bitmap? = withContext(Dispatchers.IO) {
                    runCatching {
                        if (Build.VERSION.SDK_INT >= 28) ImageDecoder.decodeBitmap(ImageDecoder.createSource(context.contentResolver, uri)) { decoder, info, _ ->
                            val longest = maxOf(info.size.width, info.size.height)
                            if (longest > 2048) decoder.setTargetSize(
                                (info.size.width * 2048L / longest).toInt().coerceAtLeast(1),
                                (info.size.height * 2048L / longest).toInt().coerceAtLeast(1),
                            )
                            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                        } else {
                            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                            context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                            options.inJustDecodeBounds = false
                            options.inSampleSize = 1
                            while (maxOf(options.outWidth, options.outHeight) / options.inSampleSize > 2048) options.inSampleSize *= 2
                            context.contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
                        }
                    }.getOrNull()
                }
                try {
                    val text = bitmap?.let { core.readNoticePhoto(it) }
                    when {
                        text.isNullOrBlank() -> message = "words.no_photo"
                        words.text.isNotBlank() -> photoWords = text
                        else -> applyPhotoWords(text)
                    }
                } finally {
                    bitmap?.recycle()
                    busy = false
                }
            }
        }
    }
    // The three ways in move to a new row when they do not fit side by side, so a word is never broken at large text.
    FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.inner), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
        QuietButton(S("words.paste"), enabled = !busy, onClick = {
            val text = clipboard.getText()?.text
            if (!text.isNullOrEmpty()) {
                words.setTextAndPlaceCursorAtEnd(text.take(4000))
                photoWords = null
                photoText = noticePhotoAfter(photoText, NoticeWordsChange.Paste)
            }
            focus.requestFocus()
        })
        QuietButton(S("words.type"), enabled = !busy, onClick = { focus.requestFocus() })
        QuietButton(S("words.photo"), enabled = !busy, onClick = {
            scope.launch {
                message = ""
                val checked = when (gate) {
                    GateState.Checking, GateState.Missing, is GateState.Ready -> core.gate.refresh()
                    else -> gate
                }
                noModel = checked !is GateState.Ready
                if (!noModel && runCatching {
                        photo.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                    }.isFailure) message = "words.no_photo"
            }
        })
    }
    HintField(
        label = S("words.text"),
        state = words,
        enabled = !busy,
        inputTransformation = InputTransformation { if (length > 4000) replace(4000, length, "") },
        modifier = Modifier.focusRequester(focus).contentReceiver { content ->
            if (content.source == TransferableContent.Source.Clipboard) {
                val clip = content.clipEntry.clipData
                if ((0 until clip.itemCount).any { !clip.getItemAt(it).text.isNullOrEmpty() }) {
                    photoText = noticePhotoAfter(photoText, NoticeWordsChange.Paste)
                }
            }
            content
        },
    )
    if (photoDigits == null) Text(S("words.review"), style = Type.small)
    else Column(Modifier.semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }) {
        Text(S("words.photo_review"), style = Type.smallBold)
        Text(S("words.photo_lookalikes"), style = Type.small)
        if (photoDigits.isNotEmpty()) Text(S("words.photo_digits", "words" to photoDigits.joinToString()), style = Type.small)
    }
    photoWords?.let { text ->
        Text(text, style = Type.small, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Tokens.inner), verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
            QuietButton(S("words.photo_use"), enabled = !busy, onClick = { applyPhotoWords(text) })
            QuietButton(S("words.photo_keep"), enabled = !busy, onClick = { photoWords = null })
        }
    }
    if (noModel) {
        if (gate == GateState.Missing) Text(S("words.no_photo"), style = Type.small)
        else ReadModelNotice(core, gate)
    }
    if (message.isNotEmpty()) Text(S(message), style = Type.small)
    if (busy) Text(S("common.reading"), style = Type.bodyBold)
    Pinned {
        ActionButton(S("words.confirm"), primary = true, enabled = !busy && (words.text.isNotBlank() || previous.isNotEmpty()), onClick = {
            busy = true
            noModel = false
            message = ""
            scope.launch {
                try {
                    if (core.confirmNotice(workspace, record.caseField("id"), words.text.toString())) {
                        photoWords = null
                        photoText = noticePhotoAfter(photoText, NoticeWordsChange.Confirm)
                        showVerdict()
                    } else message = "cases.save_failed"
                } finally {
                    busy = false
                }
            }
        })
    }
}
