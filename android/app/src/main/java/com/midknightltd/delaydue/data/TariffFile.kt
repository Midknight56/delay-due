package com.midknightltd.delaydue.data

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import java.io.ByteArrayOutputStream
import java.io.InputStream

internal const val maxFileBytes = 15 * 1024 * 1024
internal const val maxTariffChars = 256 * 1024

internal fun readLocalFile(input: InputStream, limit: Int = maxFileBytes): ByteArray {
    val data = ByteArrayOutputStream()
    val buffer = ByteArray(8192)
    while (data.size() <= limit) {
        val read = input.read(buffer, 0, minOf(buffer.size, limit + 1 - data.size()))
        if (read < 0) return data.toByteArray()
        data.write(buffer, 0, read)
    }
    error("File is too large")
}

internal data class TariffFile(val text: String, val sourceName: String, val paged: Boolean = false)

internal fun readTariffFile(context: Context, uri: Uri, fallbackName: String): TariffFile {
    val resolver = context.contentResolver
    val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
        if (it.moveToFirst()) it.getString(0) else null
    }.orEmpty().ifBlank { fallbackName }
    val type = resolver.getType(uri)
    val pdf = type == "application/pdf" || name.endsWith(".pdf", ignoreCase = true)
    require(pdf || type == "text/plain" || name.endsWith(".txt", ignoreCase = true))
    val bytes = resolver.openInputStream(uri)?.use { readLocalFile(it) } ?: error("File is missing")
    val text = if (pdf) readPdf(context, bytes) else bytes.decodeToString(throwOnInvalidSequence = true)
    val clean = if (pdf) text else text.trim().removePrefix("\uFEFF")
    require(clean.isNotBlank() && clean.length <= maxTariffChars && '\u0000' !in clean)
    val size = minOf(name.codePointCount(0, name.length), 120)
    return TariffFile(clean, name.substring(0, name.offsetByCodePoints(0, size)), pdf)
}

private fun readPdf(context: Context, bytes: ByteArray): String {
    PDFBoxResourceLoader.init(context.applicationContext)
    return PDDocument.load(bytes).use { document ->
        val stripper = PDFTextStripper().apply { sortByPosition = true }
        require(document.numberOfPages <= 10_000)
        var length = 0
        (1..document.numberOfPages).joinToString("\u000C") { page ->
            stripper.startPage = page
            stripper.endPage = page
            val text = stripper.getText(document).trim()
            length += text.length + 20
            require(length <= maxTariffChars)
            text
        }
    }
}
