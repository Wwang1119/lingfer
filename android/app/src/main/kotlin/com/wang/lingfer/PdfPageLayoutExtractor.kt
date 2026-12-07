package com.wang.lingfer

import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.OutputStreamWriter
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Extracts PDF page dimensions and raw word spans (with adjacent punctuation
 * and clearance) so `PdfXyCutAnalyzer` orders columns/lines accurately (`Stage G0`).
 */
object PdfPageLayoutExtractor {

    fun getDocumentPageSizes(path: String): List<Map<String, Double>> {
        val out = ArrayList<Map<String, Double>>()
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
            PdfRenderer(pfd).use { renderer ->
                for (i in 0 until renderer.pageCount) {
                    renderer.openPage(i).use { page ->
                        out.add(
                            mapOf(
                                "width" to page.width.toDouble().coerceAtLeast(1.0),
                                "height" to page.height.toDouble().coerceAtLeast(1.0),
                            ),
                        )
                    }
                }
            }
        }
        return out
    }

    fun extractPageWords(path: String, pageIndex: Int, language: String = "en"): Map<String, Any> {
        PDDocument.load(File(path)).use { doc ->
            if (pageIndex < 0 || pageIndex >= doc.numberOfPages) {
                return mapOf("pageText" to "", "words" to emptyList<Map<String, Any>>())
            }
            val glyphs = ArrayList<GlyphBox>(2048)
            val collector = object : PDFTextStripper() {
                override fun writeString(text: String?, textPositions: MutableList<TextPosition>?) {
                    if (textPositions == null) return
                    for (tp in textPositions) {
                        val u = tp.unicode ?: continue
                        if (u.isEmpty()) continue
                        val pw = tp.pageWidth.coerceAtLeast(1f)
                        val ph = tp.pageHeight.coerceAtLeast(1f)
                        val glyphH = max(tp.heightDir, tp.fontSizeInPt * 0.82f).coerceAtLeast(4f)
                        val left = (tp.xDirAdj / pw).coerceIn(0f, 1f)
                        val top = ((tp.yDirAdj - glyphH) / ph).coerceIn(0f, 1f)
                        val width = (tp.widthDirAdj / pw).coerceIn(0.001f, 1f)
                        val height = ((glyphH * 1.22f) / ph).coerceIn(0.004f, 0.25f)
                        val spaceW = if (tp.widthOfSpace > 0f) tp.widthOfSpace / pw else 0f
                        glyphs.add(
                            GlyphBox(
                                text = normalizeLigature(u),
                                x = left,
                                y = top,
                                w = width,
                                h = height,
                                baseline = tp.yDirAdj / ph,
                                spaceW = spaceW,
                            ),
                        )
                    }
                }
            }
            collector.sortByPosition = true
            collector.startPage = pageIndex + 1
            collector.endPage = pageIndex + 1
            val sink = ByteArrayOutputStream()
            OutputStreamWriter(sink, Charsets.UTF_8).use { writer ->
                collector.writeText(doc, writer)
            }

            val rawWords = groupGlyphsIntoWords(glyphs, language)
            val withClearance = attachClearanceAbove(rawWords)
            return mapOf(
                // Ordered pageText is reconstructed after Recursive XY-Cut in Dart using word punctuation
                "pageText" to "",
                "words" to withClearance,
            )
        }
    }

    private fun normalizeLigature(s: String): String {
        return s
            .replace("\uFB00", "ff")
            .replace("\uFB01", "fi")
            .replace("\uFB02", "fl")
            .replace("\uFB03", "ffi")
            .replace("\uFB04", "ffl")
    }

    private val camelInsideRegex = Regex("[a-z][A-Z]")

    private data class GlyphBox(
        val text: String,
        val x: Float,
        val y: Float,
        val w: Float,
        val h: Float,
        val baseline: Float,
        val spaceW: Float,
    )

    private data class WordSpan(
        val surface: String,
        val x: Float,
        val y: Float,
        val w: Float,
        val h: Float,
        val baseline: Float,
        val leadingPunct: String,
        var trailingPunct: String,
        val suspectMerged: Boolean,
    )

    private fun isCoreAlphaNum(ch: Char, lang: String): Boolean {
        if (ch in 'A'..'Z' || ch in 'a'..'z' || ch in '0'..'9') return true
        return when (lang) {
            "en" -> false
            "eu" -> (ch in '\u00C0'..'\u00D6') || (ch in '\u00D8'..'\u00F6') || (ch in '\u00F8'..'\u024F')
            "ja" -> (ch in '\u3040'..'\u30FF') || (ch in '\u3400'..'\u4DBF') || (ch in '\u4E00'..'\u9FFF') || ch == '\u3005'
            "zh" -> (ch in '\u3400'..'\u4DBF') || (ch in '\u4E00'..'\u9FFF')
            else -> (ch in '\u00C0'..'\u00D6') || (ch in '\u00D8'..'\u00F6') || (ch in '\u00F8'..'\u024F') ||
                (ch in '\u0400'..'\u04FF') || (ch in '\u0600'..'\u06FF') || (ch in '\uAC00'..'\uD7AF') || (ch in '\u1100'..'\u11FF')
        }
    }

    private fun isInstantCjkOrKana(ch: Char): Boolean {
        return (ch in '\u3040'..'\u30FF') || (ch in '\u3400'..'\u4DBF') || (ch in '\u4E00'..'\u9FFF') || ch == '\u3005'
    }

    private fun isWordChar(ch: Char, lang: String): Boolean {
        return isCoreAlphaNum(ch, lang) || ch == '\'' || ch == '\u2019' || ch == '-'
    }

    private fun groupGlyphsIntoWords(glyphs: List<GlyphBox>, lang: String): List<WordSpan> {
        val result = ArrayList<WordSpan>()
        val buf = StringBuilder()
        var leadBuf = ""
        var minX = 0f
        var minY = 0f
        var maxX = 0f
        var maxY = 0f
        var lastRight = 0f
        var lastBase = 0f
        var lastH = 0f

        fun flush(trail: String = "") {
            val raw = buf.toString().trim('\'', '\u2019')
            val hadTrailingHyphen = raw.endsWith("-") && raw.length > 1
            val trimmed = raw.trim('-')
            buf.clear()
            if (trimmed.isEmpty() || !trimmed.any { isCoreAlphaNum(it, lang) }) {
                leadBuf = ""
                return
            }
            val finalTrail = (if (hadTrailingHyphen) "-" else "") + trail
            val isSuspect = trimmed.length >= 18 || camelInsideRegex.containsMatchIn(trimmed)
            result.add(
                WordSpan(
                    surface = trimmed,
                    x = minX,
                    y = minY,
                    w = (maxX - minX).coerceAtLeast(0.004f),
                    h = (maxY - minY).coerceAtLeast(0.008f),
                    baseline = lastBase,
                    leadingPunct = leadBuf,
                    trailingPunct = finalTrail,
                    suspectMerged = isSuspect,
                ),
            )
            leadBuf = ""
        }

        for (g in glyphs) {
            val clean = g.text.filter { !it.isISOControl() }
            if (clean.isEmpty() || clean.all { it.isWhitespace() }) {
                if (buf.isNotEmpty()) flush()
                continue
            }
            val hRef = max(g.h, lastH)
            val maxGap = if (g.spaceW > 0f) {
                (g.spaceW * 0.55f).coerceAtMost(hRef * 0.40f)
            } else {
                hRef * 0.16f
            }
            val sameLine = buf.isNotEmpty() &&
                abs(g.baseline - lastBase) <= hRef * 0.55f &&
                (g.x - lastRight) <= maxGap &&
                (g.x >= lastRight - hRef * 0.35f)

            if (!sameLine && buf.isNotEmpty()) {
                flush()
            }

            for (ch in clean) {
                if (ch.isWhitespace()) {
                    if (buf.isNotEmpty()) flush()
                    continue
                }
                if (isWordChar(ch, lang)) {
                    if (isInstantCjkOrKana(ch)) {
                        if (buf.isNotEmpty()) flush()
                        minX = g.x
                        minY = g.y
                        maxX = g.x + g.w
                        maxY = g.y + g.h
                        buf.append(ch)
                        lastRight = g.x + g.w
                        lastBase = g.baseline
                        lastH = g.h
                        flush()
                        continue
                    }
                    if (buf.isEmpty()) {
                        minX = g.x
                        minY = g.y
                        maxX = g.x + g.w
                        maxY = g.y + g.h
                    } else {
                        minX = min(minX, g.x)
                        minY = min(minY, g.y)
                        maxX = max(maxX, g.x + g.w)
                        maxY = max(maxY, g.y + g.h)
                    }
                    buf.append(if (ch == '\u2019') '\'' else ch)
                    lastRight = g.x + g.w
                    lastBase = g.baseline
                    lastH = g.h
                } else if ("([{“‘「『（《【\"'".contains(ch) && buf.isEmpty()) {
                    leadBuf += ch
                } else if (buf.isNotEmpty()) {
                    flush(ch.toString())
                } else if (",.;:!?)]”’」』）》】、，。；：！？\"'".contains(ch) &&
                    result.isNotEmpty() &&
                    abs(g.baseline - result.last().baseline) <= max(g.h, 0.01f)
                ) {
                    result.last().trailingPunct += ch
                }
            }
        }
        if (buf.isNotEmpty()) flush()
        return result
    }

    private fun attachClearanceAbove(words: List<WordSpan>): List<Map<String, Any>> {
        val out = ArrayList<Map<String, Any>>(words.size)
        for (i in words.indices) {
            val w = words[i]
            var nearestBottomAbove = 0f
            val wRight = w.x + w.w
            for (j in words.indices) {
                if (i == j) continue
                val other = words[j]
                val oBottom = other.y + other.h
                if (oBottom <= w.y + w.h * 0.22f && other.baseline < w.baseline - w.h * 0.4f) {
                    val horizOverlap = min(wRight, other.x + other.w) - max(w.x, other.x)
                    if (horizOverlap > -0.02f && oBottom > nearestBottomAbove) {
                        nearestBottomAbove = oBottom
                    }
                }
            }
            val clearance = (w.y - nearestBottomAbove).coerceAtLeast(0f)
            out.add(
                mapOf(
                    "surface" to w.surface,
                    "x" to w.x.toDouble(),
                    "y" to w.y.toDouble(),
                    "w" to w.w.toDouble(),
                    "h" to w.h.toDouble(),
                    "clearanceAbove" to clearance.toDouble(),
                    "leadingPunct" to w.leadingPunct,
                    "trailingPunct" to w.trailingPunct,
                    "suspectMerged" to w.suspectMerged,
                ),
            )
        }
        return out
    }
}
