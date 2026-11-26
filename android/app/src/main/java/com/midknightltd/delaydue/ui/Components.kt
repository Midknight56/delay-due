package com.midknightltd.delaydue.ui

import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.unit.sp
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.PI
import kotlin.math.sin

// ==========================================
// Decorative line and activity indicator
// ==========================================

@Composable
fun Waterline(
    color: Color = Tokens.p.main,
    width: Dp = 48.dp,
    moving: Boolean = false,
    modifier: Modifier = Modifier
) {
    val transition = rememberInfiniteTransition(label = "waterline") // typed-ok: animation name for tools, never on screen
    val phase by if (moving) {
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 1200, easing = LinearEasing),
                repeatMode = RepeatMode.Restart
            ),
            label = "phase" // typed-ok: animation name for tools, never on screen
        )
    } else {
        androidx.compose.runtime.remember { androidx.compose.runtime.mutableFloatStateOf(0f) }
    }

    Canvas(modifier = modifier.size(width, 8.dp)) {
        val path = Path()
        val amplitude = 3.dp.toPx()
        val wavelength = 48.dp.toPx()
        val midY = size.height / 2f
        var x = 0f
        val startY = midY + amplitude * sin(phase * 2 * PI.toFloat())
        path.moveTo(0f, startY)
        while (x <= size.width) {
            val y = midY + amplitude * sin(((x / wavelength) + phase) * 2 * PI.toFloat())
            path.lineTo(x, y)
            x += 2f
        }
        drawPath(
            path = path,
            color = color,
            style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round)
        )
    }
}

@Composable
fun ReadingMark(
    word: String = S("common.reading"),
    modifier: Modifier = Modifier,
    /** Spec A 3a Loading: "A Stop button is always there." Ends the read; null shows no button. */
    onStop: (() -> Unit)? = null,
) {
    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Tokens.gap)) {
    Row(
        modifier = modifier
            .semantics(mergeDescendants = true) {
                contentDescription = word
            },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(Tokens.inner)
    ) {
        Waterline(color = Tokens.p.deviceChip, width = 48.dp, moving = true)
        Text(text = word, style = Type.bodyBold, color = Tokens.p.text)
    }
    if (onStop != null) QuietButton(text = S("common.stop"), onClick = onStop, modifier = Modifier.testTag("read-stop"))
    }
}

// ==========================================
// Buttons
// ==========================================

enum class ActionKind { Main, Second, Danger }

@Composable
fun ActionButton(
    text: String,
    primary: Boolean,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    icon: String? = null,
    onClick: () -> Unit,
) {
    ActionButton(
        text = text,
        onClick = onClick,
        modifier = modifier,
        kind = if (primary) ActionKind.Main else ActionKind.Second,
        enabled = enabled,
        icon = icon,
    )
}

@Composable
fun ActionButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: ActionKind = ActionKind.Main,
    enabled: Boolean = true,
    icon: String? = null,
) {
    val look = buttonLook(kind, enabled, Tokens.p)
    val fill = look.fill
    val ink = look.ink
    val edge = look.edge
    val shape = RoundedCornerShape(Tokens.corner)
    val raised = LocalLook.current.raisedButtons

    Box(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = Tokens.buttonHeight)
            .padding(bottom = 2.dp)
            .semantics { role = Role.Button }
            .then(if (raised) Modifier
                .clip(RoundedCornerShape(Tokens.corner))
                .background(if (look.dashed) Color.Transparent else if (kind == ActionKind.Main) Tokens.p.shade.copy(alpha = 0.35f) else edge)
                .padding(bottom = 2.dp) // creates the raised / set down 2pt edge effect
                else Modifier)
            .clip(shape)
            .background(fill)
            .then(if (look.dashed) Modifier.dashedEdge(edge, Tokens.corner) else Modifier.border(1.dp, edge, shape))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = Tokens.inner * 2, vertical = Tokens.inner),
        contentAlignment = Alignment.Center
    ) {
        // An icon sits before the words, in the words' colour; the words name the button.
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (icon != null) AppIcon(icon, tint = ink)
            Text(
                text = shown(text),
                style = Type.button,
                color = ink,
                textAlign = TextAlign.Center,
                modifier = Modifier.asWritten(text),
            )
        }
    }
}

/** How an action button looks. An off button is dashed on the raised fill, not faded (redesign of 24 Nov 2026). */
data class ButtonLook(val fill: Color, val ink: Color, val edge: Color, val dashed: Boolean)

fun buttonLook(kind: ActionKind, enabled: Boolean, p: Palette): ButtonLook = when {
    !enabled -> ButtonLook(fill = p.raised, ink = p.secondOnRaised, edge = p.line, dashed = true)
    kind == ActionKind.Main -> ButtonLook(fill = p.main, ink = p.mainText, edge = p.line, dashed = false)
    kind == ActionKind.Danger -> ButtonLook(fill = p.surface, ink = p.error, edge = p.error, dashed = false)
    else -> ButtonLook(fill = p.surface, ink = p.text, edge = p.line, dashed = false)
}

/** A 2 pt dashed edge inside the shape. */
fun Modifier.dashedEdge(color: Color, corner: Dp): Modifier = drawBehind {
    val w = 2.dp.toPx()
    drawRoundRect(
        color = color,
        topLeft = Offset(w / 2, w / 2),
        size = Size(size.width - w, size.height - w),
        cornerRadius = androidx.compose.ui.geometry.CornerRadius(corner.toPx()),
        style = Stroke(width = w, pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 4.dp.toPx()))),
    )
}

@Composable
fun QuietButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true
) {
    Box(
        modifier = modifier
            .heightIn(min = Tokens.touch)
            .widthIn(min = Tokens.touch)
            .semantics { role = Role.Button }
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = Tokens.inner),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = text,
            style = Type.bodyBold,
            color = if (enabled) Tokens.p.text else Tokens.p.text.copy(alpha = 0.45f),
            textAlign = TextAlign.Center
        )
    }
}

// ==========================================
// Chips
// ==========================================

enum class ChipKind { Device, Cloud, Waiting, Error, Plain, Edge }

/** A chip's colours. A chip with a fill has no edge; an edged chip sits on the surface with a line edge (boards of 24 Nov 2026). */
data class ChipLook(val fill: Color, val text: Color, val edge: Color?)

fun chipLook(kind: ChipKind, p: Palette, plainEdged: Boolean = Tokens.plainChipEdged): ChipLook = when (kind) {
    ChipKind.Device -> ChipLook(p.deviceChip, p.deviceChipText, null)
    ChipKind.Cloud -> ChipLook(p.cloudChip, p.cloudChipText, null)
    ChipKind.Waiting -> ChipLook(p.waiting, p.waitingText, null)
    ChipKind.Error -> ChipLook(p.error, p.background, null)
    ChipKind.Plain -> if (plainEdged) ChipLook(p.surface, p.text, p.line) else ChipLook(p.raised, p.text, null)
    ChipKind.Edge -> ChipLook(p.surface, p.text, p.line)
}

@Composable
fun ChipView(
    text: String,
    kind: ChipKind = ChipKind.Plain,
    modifier: Modifier = Modifier,
    singleLine: Boolean = false,
    icon: String? = null,
) {
    val look = chipLook(kind, Tokens.p)
    val bg = look.fill
    val fg = look.text

    val shape = RoundedCornerShape(Tokens.chipHeight / 2)
    Box(
        modifier = modifier
            .heightIn(min = Tokens.chipHeight)
            .clip(shape)
            .background(bg)
            .then(if (look.edge != null) Modifier.border(Tokens.outline, look.edge, shape) else Modifier)
            .padding(start = if (icon != null) 8.dp else 12.dp, end = 12.dp, top = 4.dp, bottom = 4.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            if (icon != null) AppIcon(icon, tint = fg, size = 16.sp)
            Text(
                text = text,
                style = Type.smallBold,
                color = fg,
                textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                softWrap = !singleLine,
                maxLines = if (singleLine) 1 else Int.MAX_VALUE,
                overflow = if (singleLine) TextOverflow.Ellipsis else TextOverflow.Clip,
            )
        }
    }
}

@Composable
fun SourceChip(
    side: String,
    modifier: Modifier = Modifier
) {
    when (side) {
        "device" -> ChipView(text = S("chip.device"), kind = ChipKind.Device, modifier = modifier)
        "cloud" -> ChipView(text = S("chip.cloud"), kind = ChipKind.Cloud, modifier = modifier)
        else -> Unit
    }
}

@Composable
fun SignalChip(
    online: Boolean,
    modifier: Modifier = Modifier
) {
    ChipView(
        text = if (online) S("chip.online") else S("chip.offline"),
        kind = if (online) ChipKind.Plain else ChipKind.Waiting,
        modifier = modifier,
        singleLine = true,
        icon = if (online) "wifi" else "wifi_off",
    )
}

@Composable
fun SyncChip(
    text: String,
    onClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    icon: String? = null,
) {
    val m = if (onClick != null) {
        modifier
            .widthIn(min = Tokens.touch)
            .heightIn(min = Tokens.touch)
            .semantics { role = Role.Button }
            .clickable(onClick = onClick)
    } else modifier

    Box(m, contentAlignment = Alignment.Center) {
        ChipView(text = text, kind = ChipKind.Plain, singleLine = true, icon = icon)
    }
}

// ==========================================
// Surfaces & Cards
// ==========================================

@Composable
fun CardBox(
    modifier: Modifier = Modifier,
    raised: Boolean = false,
    content: @Composable () -> Unit
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Tokens.corner))
            .background(if (raised) Tokens.p.raised else Tokens.p.surface)
            .border(1.dp, Tokens.p.line, RoundedCornerShape(Tokens.corner))
            .padding(Tokens.gap)
    ) {
        content()
    }
}

@Composable
fun WaitCard(
    title: String,
    line: String? = null,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Tokens.corner))
            .background(Tokens.p.waiting)
            .padding(Tokens.gap),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(text = title, style = Type.bodyBold, color = Tokens.p.waitingText)
        if (line != null) {
            Text(text = line, style = Type.small, color = Tokens.p.waitingText)
        }
    }
}

@Composable
fun ErrorLine(
    text: String,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text = "!", style = Type.smallBold, color = Tokens.p.error)
        Text(text = text, style = Type.small, color = Tokens.p.error)
    }
}

@Composable
fun SectionTitle(
    text: String,
    modifier: Modifier = Modifier
) {
    Text(
        text = text.uppercase(),
        style = Type.smallBold,
        color = Tokens.p.secondText,
        modifier = modifier
            .fillMaxWidth()
            .semantics { heading() }
    )
}

@Composable
fun FieldBox(
    label: String,
    modifier: Modifier = Modifier,
    error: String? = null,
    content: @Composable () -> Unit
) {
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(text = label, style = Type.smallBold, color = Tokens.p.secondText)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Tokens.touch)
                .clip(RoundedCornerShape(10.dp))
                .background(Tokens.p.surface)
                .border(
                    width = if (error == null) 1.dp else 2.dp,
                    color = if (error == null) Tokens.p.line else Tokens.p.error,
                    shape = RoundedCornerShape(10.dp)
                )
                .padding(horizontal = Tokens.gap),
            contentAlignment = Alignment.CenterStart
        ) {
            content()
        }
        if (error != null) {
            ErrorLine(text = error)
        }
    }
}

@Composable
fun HintField(
    label: String,
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    error: String? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
) {
    HintField(
        label = label,
        hint = placeholder,
        text = value,
        onValueChange = onValueChange,
        modifier = modifier,
        error = error,
        keyboardOptions = keyboardOptions,
    )
}

@Composable
fun HintField(
    label: String,
    hint: String,
    text: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    error: String? = null,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    visualTransformation: VisualTransformation = VisualTransformation.None,
) {
    FieldBox(label = label, error = error, modifier = modifier) {
        BasicTextField(
            value = text,
            onValueChange = onValueChange,
            visualTransformation = visualTransformation,
            textStyle = Type.body,
            cursorBrush = SolidColor(Tokens.p.focus),
            keyboardOptions = keyboardOptions,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = Tokens.touch)
                // The label sits above the box, outside the field: TalkBack reads it only from here.
                .semantics { contentDescription = label },
            decorationBox = { innerTextField ->
                HintFieldContent(hint, text.isEmpty(), innerTextField)
            }
        )
    }
}

@Composable
internal fun HintField(
    label: String,
    state: TextFieldState,
    inputTransformation: InputTransformation,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    FieldBox(label = label, error = null) {
        BasicTextField(
            state = state,
            enabled = enabled,
            inputTransformation = inputTransformation,
            textStyle = Type.body,
            cursorBrush = SolidColor(Tokens.p.focus),
            modifier = modifier.fillMaxWidth().heightIn(min = Tokens.touch)
                .semantics { contentDescription = label },
            decorator = { innerTextField -> HintFieldContent("", false, innerTextField) },
        )
    }
}

@Composable
private fun HintFieldContent(hint: String, showHint: Boolean, innerTextField: @Composable () -> Unit) {
    Box(
        modifier = Modifier.fillMaxWidth().heightIn(min = Tokens.touch)
            .padding(horizontal = Tokens.inner, vertical = 12.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        if (showHint) Text(text = hint, style = Type.body, color = Tokens.p.secondText)
        innerTextField()
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun <T> ChoiceRow(
    label: String,
    options: List<Pair<T, String>>,
    selection: T? = null,
    selected: T? = selection,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier
) {
    val active = selected ?: selection
    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(text = label, style = Type.smallBold, color = Tokens.p.secondText)
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(Tokens.gap),
            verticalArrangement = Arrangement.spacedBy(Tokens.gap),
            modifier = Modifier.fillMaxWidth()
        ) {
            options.forEach { (value, title) ->
                val chosen = active == value
                Box(
                    modifier = Modifier
                        .heightIn(min = Tokens.touch)
                        .widthIn(min = Tokens.touch)
                        .clip(CircleShape)
                        .background(if (chosen) Tokens.p.main else Tokens.p.surface)
                        .border(1.dp, Tokens.p.line, CircleShape)
                        .clickable { onSelect(value) }
                        .semantics {
                            role = Role.RadioButton
                            this.selected = chosen
                        }
                        .padding(horizontal = 14.dp, vertical = Tokens.inner),
                    contentAlignment = Alignment.Center
                ) {
                    // The chosen chip: a check icon before the words (the words stay the option's own).
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (chosen) Box(Modifier.testTag("chip-check")) { AppIcon("check", tint = Tokens.p.mainText, size = 16.sp) }
                        Text(
                            text = title,
                            style = Type.smallBold,
                            color = if (chosen) Tokens.p.mainText else Tokens.p.text
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun PalSwitch(
    title: String,
    on: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    line: String? = null,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            // toggleable, not clickable: TalkBack says "switch, on" (the drawn switch has no state of its own).
            .toggleable(value = on, role = Role.Switch, onValueChange = { onToggle() })
            .padding(horizontal = 12.dp, vertical = Tokens.inner),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(text = title, style = Type.bodyBold, color = Tokens.p.text)
            if (line != null) {
                Text(text = line, style = Type.small, color = Tokens.p.secondText)
            }
        }
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .width(52.dp)
                    .height(32.dp)
                    .clip(CircleShape)
                    .background(if (on) Tokens.p.deviceChip else Tokens.p.raised)
                    .padding(4.dp),
                contentAlignment = if (on) Alignment.CenterEnd else Alignment.CenterStart
            ) {
                Box(
                    modifier = Modifier
                        .size(24.dp)
                        .clip(CircleShape)
                        .background(if (on) Tokens.p.deviceChipText else Tokens.p.text)
                )
            }
            Text(
                text = if (on) S("common.on") else S("common.off"),
                style = Type.smallBold,
                color = Tokens.p.text,
                modifier = Modifier.widthIn(min = 28.dp)
            )
        }
    }
}

@Composable
fun AppMark(size: Dp = 28.dp, modifier: Modifier = Modifier) {
    // The app icon as a tile, as a home screen shows it: the icon's back layer fills a rounded square and the front
    // layer is drawn at 1.5 times (108 / 72), so its safe zone fills the tile.
    val context = androidx.compose.ui.platform.LocalContext.current
    // Both layers come from the launcher icon itself, so a vector or a picture foreground both work.
    val icon = androidx.compose.runtime.remember(context) {
        androidx.core.content.ContextCompat.getDrawable(context, com.midknightltd.delaydue.R.mipmap.ic_launcher)
            as? android.graphics.drawable.AdaptiveIconDrawable
    }
    Box(
        modifier = modifier.size(size).clip(RoundedCornerShape(size * 0.22f)).drawBehind {
            val w = this.size.width.toInt()
            val h = this.size.height.toInt()
            icon?.background?.let { d ->
                d.setBounds(0, 0, w, h)
                drawIntoCanvas { c -> d.draw(c.nativeCanvas) }
            }
            icon?.foreground?.let { d ->
                d.setBounds(-w / 4, -h / 4, w + w / 4, h + h / 4)
                drawIntoCanvas { c -> d.draw(c.nativeCanvas) }
            }
        },
    )
}
