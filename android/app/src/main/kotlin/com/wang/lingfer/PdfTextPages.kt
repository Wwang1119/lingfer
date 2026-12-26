package com.wang.lingfer

import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.PDPage
import com.tom_roush.pdfbox.text.PDFTextStripper
import java.io.StringWriter

/**
 * PDFBox walks the complete page tree for every writeText call, even for a
 * single-page range. A single walk preserves physical pages and avoids n²
 * traversal. Blank pages may not receive startPage or endPage callbacks.
 */
internal object PdfTextPages {
    fun extract(document: PDDocument): List<String> {
        val pages = MutableList(document.numberOfPages) { "" }
        val pageBuffer = StringWriter()
        val extractor = object : PDFTextStripper() {
            override fun endPage(page: PDPage) {
                super.endPage(page)
                val index = currentPageNo - 1
                check(index in pages.indices)
                pages[index] = pageBuffer.toString()
                pageBuffer.buffer.setLength(0)
            }
        }
        extractor.writeText(document, pageBuffer)
        return pages
    }
}
