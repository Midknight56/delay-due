package com.midknightltd.delaydue.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class NoticePhotoReviewTest {
    private val photo = "FLIGHT ZX204\n20:15  ZX204,  04:00"

    @Test fun picksUniqueDigitWordsInReadingOrder() {
        assertEquals(listOf("ZX204", "20:15", "04:00"), noticePhotoDigitWords(photo))
    }

    @Test fun numericPunctuationAndCurrencyStayInDigitWords() {
        assertEquals(listOf("$1,250.00", "1,250", "4", "5", "12"), noticePhotoDigitWords("$1,250.00 1,250 4, 5 Total 12."))
    }

    @Test fun keepsRightQuoteInsideDigitWordAndNeverReturnsMojibake() {
        val words = noticePhotoDigitWords("L\u20198x")
        assertEquals(listOf("L\u20198x"), words)
        assertFalse(words.orEmpty().any { word -> word.any { it == '\u00e2' || it == '\u20ac' || it == '\u2122' } })
    }

    @Test fun distinguishesNoCheckFromACheckWithoutDigits() {
        assertNull(noticePhotoDigitWords(null))
        val read = noticePhotoAfter(null, NoticeWordsChange.Photo, "Flight delayed")
        assertEquals(emptyList<String>(), noticePhotoDigitWords(read))
    }

    @Test fun keepsThePhotoCheckDuringEditsAndAfterAnEmptyRead() {
        assertEquals(photo, noticePhotoAfter(photo, NoticeWordsChange.Edit, "Flight ZX2O4"))
        assertEquals(photo, noticePhotoAfter(photo, NoticeWordsChange.Photo, " "))
        assertEquals(photo, noticePhotoAfter(photo, NoticeWordsChange.Photo, null))
        assertNull(noticePhotoAfter(null, NoticeWordsChange.Edit, "Typed ZX987"))
        assertNull(noticePhotoAfter(null, NoticeWordsChange.Photo, null))
    }

    @Test fun clearsTheCheckOnClearPasteOrConfirmation() {
        assertNull(noticePhotoAfter(photo, NoticeWordsChange.Edit, " "))
        assertNull(noticePhotoAfter(photo, NoticeWordsChange.Paste, "Pasted ZX987"))
        assertNull(noticePhotoAfter(photo, NoticeWordsChange.Confirm))
    }
}
