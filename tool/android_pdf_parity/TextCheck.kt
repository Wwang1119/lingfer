package com.wang.lingfer

import android.content.Context
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.pdmodel.PDPageContentStream
import com.tom_roush.pdfbox.pdmodel.font.PDType1Font
import com.tom_roush.pdfbox.pdmodel.common.PDRectangle
import com.tom_roush.pdfbox.util.Matrix
import java.io.File
import kotlin.math.abs

fun main() {
    PDFBoxResourceLoader.init(Context())
    rotatedPages()
    clearanceParity()
    PDDocument().use { doc ->
        val total = 101
        val blankPages = setOf(0, 2, 50, 98, 100)
        val expected = MutableList(total) { "" }
        repeat(total) { index ->
            val page = PDPage()
            doc.addPage(page)
            if (index !in blankPages) {
                val body = "Evidence for page " + (index + 1)
                PDPageContentStream(doc, page).use { writer ->
                    writer.beginText()
                    writer.setFont(PDType1Font.HELVETICA, 14f)
                    writer.newLineAtOffset(70f, 720f)
                    writer.showText(body)
                    writer.endText()
                }
                expected[index] = body
            }
        }
        val pages = PdfTextPages.extract(doc)
        check(pages.map { it.trim() } == expected)
        println("PDFBox single-pass extraction kept all 101 physical pages including five blank pages")
    }
}

private fun rotatedPages() {
    val file = File.createTempFile("lingfer-rotation-", ".pdf")
    try {
        PDDocument().use { doc ->
            for (angle in listOf(0, 90, 180, 270)) {
                val page = PDPage(PDRectangle(612f, 792f))
                page.cropBox = PDRectangle(36f, 36f, 540f, 720f)
                page.rotation = angle
                doc.addPage(page)
                PDPageContentStream(doc, page).use { writer ->
                    // All four rotations display a baseline at (70,80)
                    // relative to the top-left of the rotated crop box.
                    val transform = when (angle) {
                        0 -> Matrix(1f, 0f, 0f, 1f, 106f, 676f)
                        90 -> Matrix(0f, 1f, -1f, 0f, 116f, 106f)
                        180 -> Matrix(-1f, 0f, 0f, -1f, 506f, 116f)
                        else -> Matrix(0f, -1f, 1f, 0f, 496f, 686f)
                    }
                    writer.beginText()
                    writer.setFont(PDType1Font.HELVETICA, 14f)
                    writer.setTextMatrix(transform)
                    writer.showText("River bank (edge).")
                    writer.endText()
                }
            }
            val sideways = PDPage(PDRectangle(612f, 792f))
            sideways.cropBox = PDRectangle(36f, 36f, 540f, 720f)
            sideways.rotation = 90
            doc.addPage(sideways)
            PDPageContentStream(doc, sideways).use { writer ->
                writer.beginText()
                writer.setFont(PDType1Font.HELVETICA, 14f)
                writer.newLineAtOffset(106f, 676f)
                writer.showText("River")
                writer.newLineAtOffset(0f, 100f)
                writer.showText("Cropped")
                writer.endText()
            }
            doc.save(file)
        }
        for (index in 0..3) {
            val page = PdfPageLayoutExtractor.extractPageWords(file.path, index)
            val words = (page.getValue("words") as List<*>).map { it as Map<*, *> }
            val tokens = words.map { "${it["leadingPunct"]}${it["surface"]}${it["trailingPunct"]}" }
            check(tokens == listOf("River", "bank", "(edge).")) { tokens }
            val first = words.first()
            val width = if (index % 2 == 0) 540 else 720
            val height = if (index % 2 == 0) 720 else 540
            val x = (first["x"] as Double) * width
            val y = (first["y"] as Double) * height
            check(abs(x - 70.0) < 1.0 && y in 62.0..75.0) { "rotation=${index * 90}, x=$x, y=$y" }
            check((first["w"] as Double) * width in 29.0..39.0)
            check((first["h"] as Double) * height in 9.0..20.0)
        }
        val side = PdfPageLayoutExtractor.extractPageWords(file.path, 4)
        val token = (side["words"] as List<*>).single() as Map<*, *>
        check(token["surface"] == "River")
        check((token["x"] as Double) * 720 in 635.0..641.0)
        check((token["y"] as Double) * 540 in 69.0..71.0)
        check((token["h"] as Double) * 540 in 29.0..39.0)
        check(token["clearanceAbove"] == 0.0)
        println("Cropped word anchors and punctuation match for 0, 90, 180 and 270 degrees")
    } finally {
        file.delete()
    }
}

private fun clearanceParity() {
    val sample = List(2500) { i ->
        val x = (i * 17 % 96) / 100f
        val y = (i * 31 % 109) / 120f
        val height = (i % 7 + 2) / 500f
        PdfPageLayoutExtractor.WordSpan(
            "token$i", x, y, (i % 12 + 1) / 300f, height,
            y + height * 0.8f, "", "", false, 0,
        )
    }
    val actual = PdfPageLayoutExtractor.attachClearanceAbove(sample)
    for ((index, word) in sample.withIndex()) {
        var bottom = 0f
        for (candidate in sample) {
            val edge = candidate.y + candidate.h
            if (edge <= word.y + word.h * 0.22f &&
                candidate.baseline < word.baseline - word.h * 0.4f &&
                minOf(word.x + word.w, candidate.x + candidate.w) - maxOf(word.x, candidate.x) > -0.02f
            ) bottom = maxOf(bottom, edge)
        }
        check(actual[index]["clearanceAbove"] == maxOf(0f, word.y - bottom).toDouble())
    }
    println("Kotlin gloss clearance matches exhaustive search for 2500 varied boxes")
}
