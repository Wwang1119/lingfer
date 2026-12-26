package com.wang.lingfer

fun main() {
    for ((width, height) in listOf(1 to 1_000_000, 595 to 842, 9999 to 1, 300 to 500, 1 to Int.MAX_VALUE)) {
        for (request in listOf(1, 1080, 1560, 100_000, Int.MAX_VALUE)) {
            val (w, h) = PdfRenderSize.fit(width, height, request)
            check(w in 1..2560 && h in 1..4096 && w * h <= 4_194_304)
        }
    }
    check(PdfRenderSize.fit(612, 792, 1200) == PdfRenderSize(1200, 1552))
    check(runCatching { PdfRenderSize.fit(1, 0, 360) }.isFailure)
    check(runCatching { PdfRenderSize.fit(0, 1, 360) }.isFailure)
    check(runCatching { PdfRenderSize.fit(10, 10, -1) }.isFailure)
    println("PDF raster size checks passed")
}
