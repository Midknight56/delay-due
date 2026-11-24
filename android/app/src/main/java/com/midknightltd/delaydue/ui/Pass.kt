package com.midknightltd.delaydue.ui

import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/** The boarding pass card of the board: the top part, a torn line with half notches at both edges, then the stub. */
@Composable
internal fun PassCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    top: @Composable ColumnScope.() -> Unit,
    stub: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(Tokens.corner)
    Column(
        modifier.fillMaxWidth().clip(shape).background(Tokens.p.surface).border(1.5.dp, Tokens.p.line, shape)
            .then(if (onClick != null) Modifier.clickable(role = Role.Button, onClick = onClick) else Modifier),
    ) {
        Column(Modifier.fillMaxWidth().padding(start = Tokens.edge, end = Tokens.edge, top = Tokens.gap),
            verticalArrangement = Arrangement.spacedBy(Tokens.inner), content = top)
        TearLine()
        Column(Modifier.fillMaxWidth().padding(start = Tokens.edge, end = Tokens.edge, bottom = Tokens.gap),
            verticalArrangement = Arrangement.spacedBy(Tokens.inner), content = stub)
    }
}

/** A dashed tear across the pass, with a half notch cut into each edge. Drawing only; it says nothing. */
@Composable
internal fun TearLine() {
    val p = Tokens.p
    Canvas(Modifier.fillMaxWidth().height(20.dp).testTag("pass-tear")) {
        val y = size.height / 2
        val r = 7.dp.toPx()
        val edge = 1.5.dp.toPx()
        drawLine(p.line, Offset(r + 6.dp.toPx(), y), Offset(size.width - r - 6.dp.toPx(), y), strokeWidth = edge,
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx())))
        for (cx in listOf(0f, size.width)) {
            drawCircle(p.background, radius = r, center = Offset(cx, y))
            drawCircle(p.line, radius = r, center = Offset(cx, y), style = Stroke(edge))
        }
    }
}

/** Two or more equal buttons in one row; the chosen one is filled dark with a tick. The label is for screen readers. */
@Composable
internal fun <T> Segmented(label: String, options: List<Pair<T, String>>, selected: T, onSelect: (T) -> Unit, modifier: Modifier = Modifier) {
    Row(modifier.fillMaxWidth().semantics { contentDescription = label }, horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
        for ((value, title) in options) {
            val on = value == selected
            val shape = RoundedCornerShape(Tokens.corner)
            val ink = if (on) Tokens.p.background else Tokens.p.text
            Box(
                Modifier.weight(1f).heightIn(min = Tokens.buttonHeight).clip(shape)
                    .background(if (on) Tokens.p.text else Tokens.p.surface)
                    .border(1.5.dp, if (on) Tokens.p.text else Tokens.p.line, shape)
                    .clickable { onSelect(value) }
                    .semantics { role = Role.RadioButton; this.selected = on }
                    .padding(horizontal = Tokens.inner, vertical = Tokens.inner),
                contentAlignment = Alignment.Center,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (on) Box(Modifier.testTag("chip-check")) { AppIcon("check", tint = ink) }
                    Text(title, style = Type.button, color = ink, textAlign = TextAlign.Center)
                }
            }
        }
    }
}

enum class StepMark { Done, Wait, Todo }

/**
 * One step of a case in the steps card: a mark (tick, "!" or an empty ring) on a line that joins the steps,
 * the name, its state in words and a chevron. The words say the same as the mark, so colour is never the only sign.
 */
@Composable
internal fun StepRow(name: String, state: String, mark: StepMark, first: Boolean, last: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier) {
    val p = Tokens.p
    val markX = Tokens.edge + 14.dp
    // 6 dp above and below each step, as the kit's list rows: two tap areas sit 12 dp apart, the hairline in the gap.
    // The joining line is drawn over the whole step, gap included, so it stays unbroken.
    Column(
        Modifier.fillMaxWidth().drawBehind {
            val x = markX.toPx()
            val top = if (first) size.height / 2 else 0f
            val bottom = if (last) size.height / 2 else size.height
            if (top < bottom) drawLine(p.line, Offset(x, top), Offset(x, bottom), strokeWidth = 2.dp.toPx())
            if (!first) drawLine(p.hair, Offset((Tokens.edge + 36.dp).toPx(), 0f), Offset(size.width, 0f), strokeWidth = Tokens.hairline.toPx())
        }.padding(vertical = 6.dp),
    ) {
        Row(
            modifier.fillMaxWidth().heightIn(min = 56.dp)
                .clickable(role = Role.Button, onClick = onClick)
                .padding(horizontal = Tokens.edge, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
        ) {
            Box(
                Modifier.size(28.dp).clip(CircleShape).background(
                    when (mark) { StepMark.Done -> p.ok; StepMark.Wait -> p.surface; StepMark.Todo -> p.surface })
                    .then(when (mark) {
                        StepMark.Done -> Modifier
                        StepMark.Wait -> Modifier.border(2.dp, p.accentText, CircleShape)
                        StepMark.Todo -> Modifier.border(2.dp, p.text, CircleShape)
                    }).testTag("step-mark:${mark.name.lowercase()}"),
                contentAlignment = Alignment.Center,
            ) {
                when (mark) {
                    StepMark.Done -> AppIcon("check", tint = p.surface, size = Type.small.fontSize)
                    StepMark.Wait -> AppIcon("priority_high", tint = p.accentText, size = Type.small.fontSize)
                    StepMark.Todo -> Unit
                }
            }
            Column(Modifier.weight(1f)) {
                Text(name, style = Type.heading, modifier = Modifier.semantics { heading() })
                Text(state, style = Type.small, color = if (mark == StepMark.Wait) p.accentText else p.secondText)
            }
            AppIcon("chevron_right", tint = p.secondText)
        }
    }
}

/**
 * A row of equal buttons that wraps, as the board's button groups (each about 110 x the text size wide): side by side
 * while each gets about 120 dp at normal text (16 + icon 22 + 8 + the longest word + 16), grown with the font size;
 * else one under another, full width.
 */
@Composable
internal fun ButtonGroup(count: Int, content: @Composable (Modifier) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val sideBySide = maxWidth / count >= 120.dp * LocalDensity.current.fontScale
        if (sideBySide) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
            content(Modifier.weight(1f))
        } else Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(Tokens.gap)) { content(Modifier) }
    }
}

/** Where a case part hands its one next step, so the screen pins it in the bottom bar (the board's task screens). */
internal class PinSlot { var content: (@Composable () -> Unit)? by mutableStateOf(null) }

internal val LocalPin = staticCompositionLocalOf<PinSlot?> { null }

/** The part's next step: pinned at the bottom of its screen when there is a slot, else drawn in place. */
@Composable
internal fun Pinned(content: @Composable () -> Unit) {
    val slot = LocalPin.current
    if (slot == null) { content(); return }
    val latest by rememberUpdatedState(content)
    DisposableEffect(slot) {
        val pinned: @Composable () -> Unit = { latest() }
        slot.content = pinned
        onDispose { if (slot.content === pinned) slot.content = null }
    }
}
