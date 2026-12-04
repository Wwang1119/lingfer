package com.wang.lingfer.screen

import android.graphics.Rect

internal fun verifyFloatingPanelPlacement() {
    for (width in listOf(344, 690)) {
        val usable = Rect(12, 24, width - 12, 804)
        val panelWidth = if (width == 344) 296 else 319
        val rightOrb = Rect(width - 60, 140, width - 12, 188)
        val leftOrb = Rect(12, 140, 60, 188)
        val rightPanel = floatingPanelBounds(usable, rightOrb, panelWidth, 440, 8)
        val leftPanel = floatingPanelBounds(usable, leftOrb, panelWidth, 440, 8)
        check(rightPanel.right == usable.right && leftPanel.left == usable.left)
        check(rightPanel.left > leftPanel.left && rightPanel.top == leftPanel.top)
        for (top in listOf(24, 140, 365, 500, 746)) {
            val orb = Rect(12, top, 60, top + 48)
            val panel = floatingPanelBounds(usable, orb, panelWidth, 590, 8)
            check(usable.contains(panel) && !Rect.intersects(orb, panel))
            check(panel.height() > 0 && panel.width() == panelWidth)
        }
    }
}
