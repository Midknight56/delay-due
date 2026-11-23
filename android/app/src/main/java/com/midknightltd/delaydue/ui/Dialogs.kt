package com.midknightltd.delaydue.ui

import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.Context
import androidx.compose.material3.AlertDialog
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import java.time.LocalDate
import java.time.LocalTime

/**
 * The one dialog of the app. Material's AlertDialog draws its own default box when no colours are given, and the app
 * sets no Material colour scheme, so the box came out cream under light text (Pixel 6 report, 19 Nov). Every dialog
 * goes through here, and DialogContrastTest fails on a direct AlertDialog call anywhere else in ui/.
 */
@Composable
fun ThemedDialog(
    onDismissRequest: () -> Unit,
    confirmButton: @Composable () -> Unit,
    modifier: Modifier = Modifier,
    dismissButton: (@Composable () -> Unit)? = null,
    title: (@Composable () -> Unit)? = null,
    text: (@Composable () -> Unit)? = null,
) {
    AlertDialog(
        onDismissRequest = onDismissRequest,
        confirmButton = confirmButton,
        modifier = modifier,
        dismissButton = dismissButton,
        title = title,
        text = text,
        containerColor = Tokens.p.surface,
        titleContentColor = Tokens.p.text,
        textContentColor = Tokens.p.text,
        iconContentColor = Tokens.p.text,
    )
}

private fun pickerTheme(dark: Boolean) =
    if (dark) android.R.style.Theme_Material_Dialog_Alert else android.R.style.Theme_Material_Light_Dialog_Alert

internal fun pickFlightDate(context: Context, dark: Boolean, initial: LocalDate, onPick: (LocalDate) -> Unit) {
    DatePickerDialog(context, pickerTheme(dark), { _, year, month, day ->
        onPick(LocalDate.of(year, month + 1, day))
    }, initial.year, initial.monthValue - 1, initial.dayOfMonth).show()
}

internal fun pickFlightTime(context: Context, dark: Boolean, initial: LocalTime, onPick: (LocalTime) -> Unit) {
    TimePickerDialog(context, pickerTheme(dark), { _, hour, minute ->
        onPick(LocalTime.of(hour, minute))
    }, initial.hour, initial.minute, true).show()
}
