package com.wang.lingfer.screen

import android.graphics.Rect
import kotlin.math.roundToInt

/** Align the panel with the orb and leave the orb available for the next drag. */
internal fun floatingPanelBounds(space: Rect, orb: Rect, width: Int, height: Int, gap: Int): Rect {
    val panelWidth = width.coerceIn(1, space.width().coerceAtLeast(1))
    val fraction = ((orb.left - space.left).toFloat() /
        (space.width() - orb.width()).coerceAtLeast(1)).coerceIn(0f, 1f)
    val left = space.left + ((space.width() - panelWidth) * fraction).roundToInt()
    val below = (space.bottom - orb.bottom - gap).coerceAtLeast(0)
    val above = (orb.top - gap - space.top).coerceAtLeast(0)
    val placeBelow = below >= height || (above < height && below >= above)
    val available = if (placeBelow) below else above
    val panelHeight = height.coerceIn(1, available.coerceAtLeast(1))
    val top = (if (placeBelow) orb.bottom + gap else orb.top - gap - panelHeight)
        .coerceIn(space.top, (space.bottom - panelHeight).coerceAtLeast(space.top))
    return Rect(left, top, left + panelWidth, top + panelHeight)
}
