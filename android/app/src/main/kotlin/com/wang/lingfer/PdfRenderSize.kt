package com.wang.lingfer

import kotlin.math.sqrt

/** Keep each decoded ARGB page below 16 MiB. See PdfPageGeometry.rasterSize on iOS. */
internal data class PdfRenderSize(val width: Int, val height: Int) {
    companion object {
        fun fit(width: Int, height: Int, requestedWidth: Int): PdfRenderSize {
            require(width > 0 && height > 0 && requestedWidth > 0)
            val ratio = height.toDouble() / width
            val w = minOf(
                requestedWidth.coerceIn(360, 2560).toDouble(),
                4096.0 / ratio,
                sqrt(4_194_304.0 / ratio),
            )
            return PdfRenderSize(w.toInt().coerceAtLeast(1), (w * ratio).toInt().coerceAtLeast(1))
        }
    }
}
