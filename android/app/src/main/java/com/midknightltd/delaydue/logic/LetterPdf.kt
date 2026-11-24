package com.midknightltd.delaydue.logic

import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.Spannable
import android.text.SpannableStringBuilder
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import java.io.OutputStream

internal fun writeLetterPdf(letter: LetterDraft, output: OutputStream) {
    val width = 612
    val height = 792
    val margin = 48
    val text = SpannableStringBuilder(letter.subject).append("\n\n").append(letter.body)
    text.setSpan(StyleSpan(Typeface.BOLD), 0, letter.subject.length, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
    text.setSpan(RelativeSizeSpan(1.3f), 0, letter.subject.length, Spannable.SPAN_EXCLUSIVE_EXCLUSIVE)
    val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.BLACK
        textSize = 12f
    }
    val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, width - 2 * margin)
        .setAlignment(Layout.Alignment.ALIGN_NORMAL)
        .setLineSpacing(3f, 1f)
        .build()
    val document = PdfDocument()
    try {
        var first = 0
        var pageNumber = 1
        while (first < layout.lineCount) {
            val top = layout.getLineTop(first)
            var end = first + 1
            while (end < layout.lineCount && layout.getLineTop(end + 1) - top <= height - 2 * margin) end++
            val page = document.startPage(PdfDocument.PageInfo.Builder(width, height, pageNumber++).create())
            try {
                page.canvas.apply {
                    translate(margin.toFloat(), (margin - top).toFloat())
                    clipRect(0, top, width - 2 * margin, layout.getLineTop(end))
                    layout.draw(this)
                }
            } finally {
                document.finishPage(page)
            }
            first = end
        }
        document.writeTo(output)
    } finally {
        document.close()
    }
}
