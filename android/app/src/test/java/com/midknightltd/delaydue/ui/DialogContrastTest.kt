package com.midknightltd.delaydue.ui

import android.graphics.Bitmap
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.isDialog
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.a11y.Contrast
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class DialogContrastTest {
    @get:Rule val rule = createComposeRule()

    @Test fun noScreenCallsMaterialsDialogOrPopupsDirectly() {
        val direct = Regex("""(?<![\w])(AlertDialog|DatePickerDialog|DatePicker|TimePicker|DropdownMenu|ModalBottomSheet)\(""")
        val found = File("src/main/java/com/midknightltd/delaydue/ui").walk().filter { it.isFile && it.name.endsWith(".kt") && it.name != "Dialogs.kt" }
            .flatMap { f -> f.readLines().mapIndexedNotNull { i, l -> if (direct.containsMatchIn(l)) "${f.name}:${i + 1}" else null } }.toList()
        assertEquals(emptyList(), found, "use ThemedDialog")
    }

    private fun boxColour(b: Bitmap): Int = (0 until b.height step 2).flatMap { y -> (0 until b.width step 2).map { x -> b.getPixel(x, y) } }
        .filter { (it ushr 24) == 0xFF }.groupingBy { it }.eachCount().maxBy { it.value }.key

    @Test fun theDialogDrawsOnThePaletteSurface() {
        val palette = Palette.default
        rule.setContent {
            ThemedDialog(
                onDismissRequest = {},
                title = { Text(S("common.save"), style = Type.title) },
                confirmButton = { TextButton(onClick = {}) { Text(S("common.save"), color = palette.text) } },
            )
        }
        val box = boxColour(rule.onNode(isDialog()).captureToImage().asAndroidBitmap())
        assertEquals(palette.surface.toArgb(), box)
        assertTrue(Contrast.ratio(palette.text.toArgb(), box) >= 4.5)
    }
}
