package com.midknightltd.delaydue.logic

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals

// Android's regex engine (ICU) refuses a brace that is not part of a count such as {2} or {1,3}; the JVM's engine
// takes a bare }. So a pattern can pass every Robolectric test and crash the phone (Airline's words, 24 Nov 2026:
// PatternSyntaxException near index 60 of \{pack\.(...)}). This reads every pattern literal in the app code.
class RegexAndroidRulesTest {
    @Test fun everyPatternLiteralKeepsAndroidsBraceRule() {
        val root = File("src/main/java")
        val hits = root.walkTopDown().filter { it.extension == "kt" || it.extension == "java" }.flatMap { file ->
            patternLiterals(file.readText()).flatMap { (line, pattern) ->
                braceProblems(pattern).map { "${file.relativeTo(root).invariantSeparatorsPath}:$line $it in $pattern" }
            }
        }.toList()
        assertEquals(emptyList(), hits)
    }

    @Test fun theRuleCatchesTheCrashLineAndPassesCounts() {
        assertEquals(1, braceProblems("""\{pack\.(control_examples|safety_examples|outside_examples)}""").size)
        assertEquals(0, braceProblems("""\{pack\.(control_examples|safety_examples|outside_examples)\}""").size)
        assertEquals(0, braceProblems("""\d{2,4}[{}]x{3}y{1,}\p{L}\x{2010}""").size)
        assertEquals(1, braceProblems("""a{b""").size)
    }

    companion object {
        private val call = Regex("""(?:\bRegex|toRegex|Pattern\.compile)\(\s*("${"\"\""}|")""")

        /** (line, pattern) for each literal passed straight to Regex(, toRegex( or Pattern.compile(. */
        fun patternLiterals(source: String): List<Pair<Int, String>> = call.findAll(source).mapNotNull { m ->
            val quote = m.groupValues[1]
            val start = m.range.last + 1
            val line = source.substring(0, m.range.first).count { it == '\n' } + 1
            if (quote.length == 3) {
                val end = source.indexOf("\"\"\"", start).takeIf { it >= 0 } ?: return@mapNotNull null
                line to source.substring(start, end)
            } else {
                val out = StringBuilder()
                var i = start
                while (i < source.length && source[i] != '"') {
                    if (source[i] == BACKSLASH && i + 1 < source.length) { out.append(if (source[i + 1] == BACKSLASH) "$BACKSLASH" else "$BACKSLASH${source[i + 1]}"); i += 2 }
                    else out.append(source[i++])
                }
                line to out.toString()
            }
        }.toList()

        private val BACKSLASH = 92.toChar()
        private val count = Regex("""\{\d+(,\d*)?\}""")

        /** Each brace Android's engine refuses: a { that does not start a count, a } that does not end one. */
        fun braceProblems(pattern: String): List<String> {
            val out = mutableListOf<String>()
            var i = 0
            var inClass = false
            while (i < pattern.length) {
                val c = pattern[i]
                when {
                    c == BACKSLASH -> {
                        // \p{L}, \P{..}, \x{..}, \N{..} carry their own braces.
                        val named = i + 2 < pattern.length && pattern[i + 1] in "pPxN" && pattern[i + 2] == '{'
                        i = if (named) pattern.indexOf('}', i + 2).let { if (it < 0) pattern.length else it + 1 } else i + 2
                        continue
                    }
                    inClass -> if (c == ']') inClass = false
                    c == '[' -> inClass = true
                    c == '{' -> {
                        val m = count.matchAt(pattern, i)
                        if (m != null) { i = m.range.last + 1; continue }
                        out += "unescaped { at $i"
                    }
                    c == '}' -> out += "unescaped } at $i"
                }
                i++
            }
            return out
        }
    }
}
