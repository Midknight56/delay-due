package com.midknightltd.delaydue.ui

internal enum class NoticeWordsChange { Photo, Edit, Paste, Confirm }

internal fun noticePhotoAfter(previous: String?, change: NoticeWordsChange, text: String? = null): String? =
    when (change) {
        NoticeWordsChange.Photo -> text?.takeIf { it.isNotBlank() } ?: previous
        NoticeWordsChange.Edit -> previous.takeUnless { text.isNullOrBlank() }
        NoticeWordsChange.Paste, NoticeWordsChange.Confirm -> null
    }

private val noticeWord = Regex("""(?:[$\u00a3\u20ac](?=\p{Nd}))?[\p{L}\p{M}\p{N}]+(?:[-:/_'\u2019][\p{L}\p{M}\p{N}]+|(?<=\p{Nd})[,.](?=\p{Nd})[\p{L}\p{M}\p{N}]+)*""")
private val noticeDigit = Regex("""\p{Nd}""")

internal fun noticePhotoDigitWords(photo: String?): List<String>? = photo?.let {
    noticeWord.findAll(it).map { match -> match.value }
        .filter(noticeDigit::containsMatchIn).distinct().toList()
}
