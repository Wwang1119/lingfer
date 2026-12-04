package com.wang.lingfer.screen

import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Decisions for the live reading overlay that do not need a window or a bitmap.
 * The view and OCR code call these so a scroll, a card, and a mask stay one behavior.
 */
internal const val OVERLAY_FLAG_SLIPPERY = 0x20000000

internal data class ReadingBox(
    val left: Float,
    val top: Float,
    val right: Float,
    val bottom: Float,
) {
    val width: Float get() = right - left
    val height: Float get() = bottom - top
    val centerX: Float get() = (left + right) / 2f
    val centerY: Float get() = (top + bottom) / 2f
    val isEmpty: Boolean get() = width <= 0f || height <= 0f

    fun contains(x: Float, y: Float) = x >= left && x < right && y >= top && y < bottom

    fun intersects(other: ReadingBox): Boolean =
        left < other.right && right > other.left && top < other.bottom && bottom > other.top

    fun intersectionArea(other: ReadingBox): Float {
        val w = min(right, other.right) - max(left, other.left)
        val h = min(bottom, other.bottom) - max(top, other.top)
        return if (w <= 0f || h <= 0f) 0f else w * h
    }

    fun inflate(pad: Float) = ReadingBox(left - pad, top - pad, right + pad, bottom + pad)

    fun coerceInside(bounds: ReadingBox): ReadingBox {
        val w = width
        val h = height
        val x = left.coerceIn(bounds.left, max(bounds.left, bounds.right - w))
        val y = top.coerceIn(bounds.top, max(bounds.top, bounds.bottom - h))
        return ReadingBox(x, y, x + w, y + h)
    }
}

internal object OverlayGesture {
    /** A paragraph or word opens only when the finger settles. Past the slop, the reader keeps the scroll. */
    fun isTap(dx: Float, dy: Float, slop: Float) = abs(dx) <= slop && abs(dy) <= slop
}

/**
 * Invisible hit beside the first line only. Nothing is drawn here.
 * A long paragraph does not get a handle at its vertical centre.
 * Returns null when the hit would cover the text or sit on the bezel.
 */
internal fun firstLineTarget(
    text: ReadingBox,
    safe: ReadingBox,
    right: Boolean,
    width: Float,
    lineHeight: Float,
    edgeInset: Float,
    gap: Float,
): ReadingBox? {
    val height = lineHeight.coerceAtMost(28f)
    if (width <= 0f || height < 8f || safe.width < width + edgeInset * 2) return null
    val top = text.top.coerceIn(safe.top, (safe.bottom - height).coerceAtLeast(safe.top))
    if (top > text.top + 1f) return null
    val x = if (right) {
        val minX = text.right + gap
        val maxX = safe.right - edgeInset - width
        if (minX > maxX + 0.5f) return null
        minX
    } else {
        val maxX = text.left - gap - width
        val minX = safe.left + edgeInset
        if (maxX + 0.5f < minX) return null
        maxX
    }
    val box = ReadingBox(x, top, x + width, top + height)
    if (box.intersects(text)) return null
    if (box.left < safe.left + edgeInset - 0.5f || box.right > safe.right - edgeInset + 0.5f) return null
    return box
}

/** Shorter hits, with a gap, so a dense margin never becomes one solid touch column. */
internal fun firstLineHeights(tops: List<Float>, desired: Float, gap: Float, minimum: Float): List<Float> {
    if (tops.isEmpty()) return emptyList()
    val order = tops.indices.sortedBy { tops[it] }
    val heights = FloatArray(tops.size)
    for (position in order.indices) {
        val index = order[position]
        val next = order.getOrNull(position + 1)?.let { tops[order[it]] }
        val room = if (next == null) desired else next - tops[index] - gap
        val height = min(desired, room)
        heights[index] = if (height < minimum) 0f else height
    }
    return heights.toList()
}

/** The captured page went away, so the overlay must not stay on top of something else. */
internal fun clearOverlayWhenCaptureHidden(captureVisible: Boolean) = !captureVisible

/**
 * One wash rectangle per line, padded only a little, so a paragraph is not one block
 * that swallows the margin or the next paragraph.
 */
internal fun sourceWash(lines: List<ReadingBox>, padX: Float, padY: Float): List<ReadingBox> {
    val sorted = lines.filter { !it.isEmpty }.sortedBy { it.top }
    return sorted.mapIndexed { index, line ->
        val above = sorted.getOrNull(index - 1)?.let { line.top - it.bottom } ?: padY * 4
        val below = sorted.getOrNull(index + 1)?.let { it.top - line.bottom } ?: padY * 4
        val up = min(padY, max(0f, above / 2f - 0.5f))
        val down = min(padY, max(0f, below / 2f - 0.5f))
        ReadingBox(line.left - padX, line.top - up, line.right + padX, line.bottom + down)
    }
}

/**
 * A sheet that does not cover the source. Width and height shrink to the open gap.
 * Null means the only remaining place is on top of the paragraph.
 */
internal fun clearSheet(
    column: ReadingBox,
    safe: ReadingBox,
    maxWidth: Float,
    maxHeight: Float,
    minWidth: Float,
    minHeight: Float,
    gap: Float,
): ReadingBox? {
    val options = mutableListOf<Pair<ReadingBox, Boolean>>()
    fun add(box: ReadingBox, beside: Boolean) {
        if (box.width < minWidth - 0.5f || box.height < minHeight - 0.5f) return
        if (box.left < safe.left - 0.5f || box.top < safe.top - 0.5f ||
            box.right > safe.right + 0.5f || box.bottom > safe.bottom + 0.5f
        ) return
        if (box.intersects(column)) return
        options.add(box to beside)
    }
    val rightW = min(maxWidth, safe.right - column.right - gap)
    if (rightW >= minWidth) {
        val h = min(maxHeight, safe.height)
        val top = column.top.coerceIn(safe.top, (safe.bottom - h).coerceAtLeast(safe.top))
        if (top <= column.top + 1f) add(ReadingBox(column.right + gap, top, column.right + gap + rightW, top + h), true)
    }
    val leftW = min(maxWidth, column.left - safe.left - gap)
    if (leftW >= minWidth) {
        val h = min(maxHeight, safe.height)
        val top = column.top.coerceIn(safe.top, (safe.bottom - h).coerceAtLeast(safe.top))
        if (top <= column.top + 1f) add(ReadingBox(column.left - gap - leftW, top, column.left - gap, top + h), true)
    }
    val belowH = min(maxHeight, safe.bottom - column.bottom - gap)
    if (belowH >= minHeight) {
        val w = min(maxWidth, safe.width)
        val left = column.left.coerceIn(safe.left, (safe.right - w).coerceAtLeast(safe.left))
        add(ReadingBox(left, column.bottom + gap, left + w, column.bottom + gap + belowH), false)
    }
    val aboveH = min(maxHeight, column.top - safe.top - gap)
    if (aboveH >= minHeight) {
        val w = min(maxWidth, safe.width)
        val left = column.left.coerceIn(safe.left, (safe.right - w).coerceAtLeast(safe.left))
        add(ReadingBox(left, column.top - gap - aboveH, left + w, column.top - gap), false)
    }
    return options.minByOrNull { (box, beside) ->
        (maxWidth - box.width) + (maxHeight - box.height) * .2f + if (beside) -480f else 0f
    }?.first
}

/** Keep a card beside the paragraph when that paragraph only shifts. */
internal fun followCard(card: ReadingBox, from: ReadingBox, to: ReadingBox, safe: ReadingBox): ReadingBox {
    val dx = to.centerX - from.centerX
    val dy = to.centerY - from.centerY
    return ReadingBox(card.left + dx, card.top + dy, card.right + dx, card.bottom + dy).coerceInside(safe)
}

private val paragraphWhitespace = Regex("\\s+")

internal fun sameParagraphSource(a: String, b: String): Boolean {
    val left = a.trim().replace(paragraphWhitespace, " ")
    return left.isNotEmpty() && left == b.trim().replace(paragraphWhitespace, " ")
}

internal fun sourceRelated(a: String, b: String): Boolean {
    val left = a.trim()
    val right = b.trim()
    if (left.isEmpty() || right.isEmpty()) return false
    if (left == right) return true
    val sample = 24
    if (left.length >= sample && right.contains(left.take(sample))) return true
    if (right.length >= sample && left.contains(right.take(sample))) return true
    return false
}

/** True when this OCR page is still the page the card was opened on. */
internal fun sharesPage(previous: Set<String>, incoming: Collection<String>): Boolean {
    if (previous.isEmpty() || incoming.isEmpty()) return false
    val hits = previous.count { prev -> incoming.any { sourceRelated(prev, it) } }
    return hits * 2 >= previous.size
}

internal object ReadingPlacement {
    /**
     * Put the note beside the paragraph when the margin can hold it, otherwise above or below.
     * Covering the selected paragraph is only the last resort, when the page has no open space.
     */
    fun card(
        column: ReadingBox,
        marker: ReadingBox,
        width: Float,
        height: Float,
        safe: ReadingBox,
        avoid: List<ReadingBox>,
        gap: Float,
    ): ReadingBox {
        val clear = mutableListOf<ReadingBox>()
        fun offer(raw: ReadingBox) {
            val box = raw.coerceInside(safe)
            if (box.width + 0.5f < width || box.height + 0.5f < height) return
            if (box.intersects(column) || box.intersects(marker)) return
            if (avoid.any { box.intersects(it) }) return
            clear.add(box)
        }
        if (safe.right - column.right - gap >= width) {
            offer(ReadingBox(column.right + gap, marker.top, column.right + gap + width, marker.top + height))
        }
        if (column.left - safe.left - gap >= width) {
            offer(ReadingBox(column.left - gap - width, marker.top, column.left - gap, marker.top + height))
        }
        offer(ReadingBox(column.left, column.bottom + gap, column.left + width, column.bottom + gap + height))
        offer(ReadingBox(column.left, column.top - gap - height, column.left + width, column.top - gap))
        if (clear.isNotEmpty()) {
            return clear.minBy { box ->
                val dx = max(0f, abs(marker.centerX - box.centerX) - box.width / 2f)
                val dy = max(0f, abs(marker.centerY - box.centerY) - box.height / 2f)
                val beside = box.left >= column.right - 1f || box.right <= column.left + 1f
                // An open margin keeps this paragraph and the next one readable.
                dx + dy + if (beside) -720f else 0f
            }
        }
        fun fallback(x: Float, y: Float) = ReadingBox(x, y, x + width, y + height).coerceInside(safe)
        val crowded = listOf(
            fallback(column.right + gap, marker.top),
            fallback(column.left - width - gap, marker.top),
            fallback(column.left, column.bottom + gap),
            fallback(column.left, column.top - height - gap),
            fallback(column.left, marker.bottom + gap),
            fallback(column.left, marker.top - height - gap),
        )
        return crowded.minBy { box ->
            val covered = box.intersectionArea(column) + box.intersectionArea(marker) +
                avoid.sumOf { box.intersectionArea(it).toDouble() }
            val dx = max(0f, abs(marker.centerX - box.centerX) - box.width / 2f)
            val dy = max(0f, abs(marker.centerY - box.centerY) - box.height / 2f)
            covered * 4 + dx + dy
        }
    }
}

/** Samples of the same capture, excluding our windows and system bars. */
internal class ReadingCaptureFrame(
    val width: Int,
    val height: Int,
    val capturedAt: Long,
    private val samples: IntArray,
) {
    fun matches(other: ReadingCaptureFrame): Boolean {
        if (width != other.width || height != other.height || samples.size != other.samples.size) return false
        var compared = 0
        var changed = 0
        for (index in samples.indices) {
            val before = samples[index]
            val after = other.samples[index]
            if (before < 0 || after < 0) continue
            compared++
            if (abs(before - after) > 24) changed++
        }
        return compared >= samples.size / 2 && compared > 0 && changed <= compared * .003f
    }
}

/** One explicit request can outlive a menu but cannot cross a page or settings change. */
internal class PendingPageComparison {
    class Request(
        val frame: ReadingCaptureFrame?,
        val settings: String,
        val readyAt: Long,
        val expiresAt: Long,
    )

    private val pending = AtomicReference<Request?>()
    val waiting get() = pending.get() != null

    fun waitFor(frame: ReadingCaptureFrame?, settings: String, readyAt: Long, expiresAt: Long): Request =
        Request(frame, settings, readyAt, expiresAt).also { pending.set(it) }

    fun cancel(): Boolean = pending.getAndSet(null) != null

    fun expire(request: Request): Boolean = pending.compareAndSet(request, null)

    fun observe(frame: ReadingCaptureFrame): Boolean {
        val request = pending.get() ?: return false
        return frame.capturedAt >= request.readyAt && request.frame?.matches(frame) == false && expire(request)
    }

    fun take(frame: ReadingCaptureFrame, settings: String, now: Long, readable: Boolean): Boolean {
        val request = pending.get() ?: return false
        if (now >= request.expiresAt) return false
        if (settings != request.settings) {
            expire(request)
            return false
        }
        if (frame.capturedAt < request.readyAt) return false
        if (request.frame?.matches(frame) == false) {
            expire(request)
            return false
        }
        return readable && expire(request)
    }
}

internal object OcrNoise {
    fun luminance(rgb: Int): Int {
        val r = (rgb shr 16) and 0xFF
        val g = (rgb shr 8) and 0xFF
        val b = rgb and 0xFF
        return (r * 299 + g * 587 + b * 114) / 1000
    }

    /** Nearby paper wins. Ink is never used as a fill, or the mask itself becomes a glyph. */
    fun paperColor(samples: List<Int>, fallback: Int = 0xFFFFFFFF.toInt()): Int {
        val paper = samples.filter { luminance(it) >= 186 }
        if (paper.isEmpty()) return fallback
        return paper.maxBy { luminance(it) }
    }

    /** Status and navigation bands. Capped so a short capture is not painted away. */
    fun chromeHeight(viewHeight: Int, minPx: Float, fraction: Float, capFraction: Float): Float {
        if (viewHeight <= 0) return 0f
        return max(minPx, viewHeight * fraction).coerceAtMost(viewHeight * capFraction)
    }

    fun wordBlocked(word: ReadingBox, letters: Int, masks: List<ReadingBox>): Boolean {
        if (word.isEmpty || masks.isEmpty()) return false
        val area = (word.width * word.height).coerceAtLeast(1f)
        return masks.any { mask ->
            val overlap = word.intersectionArea(mask)
            overlap > 0f && (mask.contains(word.centerX, word.centerY) || overlap / area >= 0.22f || letters <= 2)
        }
    }

    /** A short token that sits entirely in the status or navigation band. */
    fun chromeCrumb(text: String, box: ReadingBox, height: Int, isReading: (String) -> Boolean): Boolean {
        if (height <= 0) return false
        val topBand = height * 0.05f
        val bottomBand = height * 0.04f
        val inChrome = box.bottom <= topBand + 0.5f || box.top >= height - bottomBand - 0.5f
        if (!inChrome) return false
        val value = text.trim()
        return value.isEmpty() || !isReading(value)
    }

    private val translationSource = Regex("""(?:英语|English)\s*[→➜]?""")
    private val translationSelector = Regex("""中文\s*[(（]\s*简体中文\s*[)）]\s*[vV∨˅⌄▾▼]""")
    private val translationSelectorRow = Regex("""(?:英语|English)\s*[→➜]\s*${translationSelector.pattern}""")
    private const val addressPath = """[\p{L}\p{N}/._~:?@&=+#%…-]"""
    private const val domain = """(?:[a-z0-9-]+\.)+[a-z]{2,24}"""
    private const val port = """(?::[0-9]{1,5})?"""
    private val browserAddress = Regex(
        """(?:https?://${domain}${port}(?:/${addressPath}*)?|${domain}${port}/${addressPath}+|(?:https?://)?(?:127\.0\.0\.1|localhost):[0-9]{1,5}/${addressPath}+)""",
        RegexOption.IGNORE_CASE,
    )
    private val addressRowControl = Regex("""(?:[0-9]{1,2}\+?|C|↻|⟳|☰|≡|三|⋯)""")
    private val tabStripControl = Regex("""[+×<>‹›〈〉•·☰≡⋯…↻⟳]{1,2}""")

    /** Confirm an address against browser tabs or the controls on the address row. */
    fun browserToolbarRows(rows: List<Pair<String, ReadingBox>>, width: Int, height: Int): Set<Int> {
        if (width <= 0 || height <= 0) return emptySet()
        val top = rows.withIndex().filter { (_, row) ->
            val box = row.second
            !box.isEmpty && box.top >= 0f && box.bottom <= height * .18f
        }
        return buildSet {
            for ((addressIndex, row) in top) {
                val (text, address) = row
                val value = text.trim()
                if (!browserAddress.matches(value)) continue
                // The address is inset from the ordinary leading edge of prose.
                if (address.left !in width * .18f..width * .62f ||
                    address.right > width * .84f || address.width < address.height * 4f) continue

                val titles = top.filter { (_, candidate) ->
                    val (label, box) = candidate
                    val title = label.trim().trimEnd('.', '…')
                    address.top - box.bottom in 0f..address.height * 2.6f &&
                        box.height in address.height * .6f..address.height * 1.5f &&
                        box.width <= width * .24f && title.length in 2..42 &&
                        title.count(Char::isLetter) >= 2 &&
                        title.none { it in "/:!?。！？" }
                }
                val lastTitle = titles.maxByOrNull { it.value.second.bottom }?.value?.second
                val tabs = if (lastTitle != null) spacedToolbarRow(titles, lastTitle, max(width * .035f, address.height))
                    else emptyList()
                val edgeActions = top.filter { (_, candidate) ->
                    val (label, box) = candidate
                    val action = label.trim().trimStart('•', '·').trim()
                    box.left >= max(width * .78f, address.right + address.height * 2f) &&
                        onSameRow(box, address) &&
                        (action == "聊天" || action.equals("Copilot", ignoreCase = true))
                }
                val repeatedTitle = tabs.map { it.value.first.trim().trimEnd('.', '…').lowercase() }.distinct().size < tabs.size
                val addressClipped = value.endsWith('…') || value.endsWith("...")
                val pairedTabs = tabs.size >= 2 && (edgeActions.isNotEmpty() ||
                    addressClipped && tabs.size >= 3 && repeatedTitle)
                val farRightActions = edgeActions.filter { (_, action) ->
                    val box = action.second
                    address.left >= width * .27f && box.right >= width * .9f &&
                        box.left - address.right >= width * .18f
                }
                // OCR can miss the labels above the address. A separate compact
                // control or dispersed tab-strip symbols corroborate this layout.
                val controls = top.filter { (_, candidate) ->
                    val (label, box) = candidate
                    addressRowControl.matches(label.trim()) && onSameRow(box, address) &&
                        box.left >= max(width * .57f, address.right + address.height * .65f) &&
                        box.width in address.height * .35f..address.height * 3.2f &&
                        box.height in address.height * .32f..address.height * 1.6f &&
                        farRightActions.any { (_, action) -> action.second.left - box.right >= address.height * .65f }
                }
                val fragments = if (!pairedTabs && farRightActions.isNotEmpty() && controls.isEmpty())
                    tabStripFragments(top, address, width) else emptyList()
                if (!pairedTabs && controls.isEmpty() && fragments.isEmpty()) continue
                add(addressIndex)
                if (pairedTabs) tabs.forEach { add(it.index) }
                edgeActions.forEach { add(it.index) }
                controls.forEach { add(it.index) }
                fragments.forEach { add(it.index) }
            }
        }
    }

    private fun tabStripFragments(
        rows: List<IndexedValue<Pair<String, ReadingBox>>>, address: ReadingBox, width: Int,
    ): List<IndexedValue<Pair<String, ReadingBox>>> {
        val fragments = rows.filter { (_, row) ->
            val (label, box) = row
            label.trim().length in 1..4 && address.top - box.bottom in 0f..address.height * 2.6f &&
                box.height in address.height * .4f..address.height * 1.5f && box.width <= address.height * 4f
        }
        for ((_, row) in fragments.filter { tabStripControl.matches(it.value.first.trim()) }) {
            val spaced = spacedToolbarRow(fragments, row.second, max(width * .045f, address.height))
            if (spaced.size >= 3 && spaced.first().value.second.left <= width * .2f &&
                spaced.last().value.second.right >= width * .43f && spaced.any { tabStripControl.matches(it.value.first.trim()) }) {
                return spaced
            }
        }
        return emptyList()
    }

    private fun spacedToolbarRow(
        rows: List<IndexedValue<Pair<String, ReadingBox>>>, anchor: ReadingBox, gap: Float,
    ): List<IndexedValue<Pair<String, ReadingBox>>> = buildList {
        for (row in rows.filter { onSameRow(it.value.second, anchor) }.sortedBy { it.value.second.left }) {
            val previous = lastOrNull()?.value?.second
            if (previous == null || row.value.second.left - previous.right >= gap) add(row)
        }
    }

    private fun onSameRow(first: ReadingBox, second: ReadingBox): Boolean =
        min(first.bottom, second.bottom) - max(first.top, second.top) >= min(first.height, second.height) * .6f

    /** Match a top browser translation bar by its adjacent language controls. */
    fun translationBarRows(rows: List<Pair<String, ReadingBox>>, width: Int, height: Int): Set<Int> {
        val topRows = rows.withIndex().filter { (_, row) ->
            val box = row.second
            !box.isEmpty && box.top >= 0f && box.bottom <= height * .20f
        }
        return buildSet {
            for ((index, row) in topRows) {
                val (text, source) = row
                if (translationSelectorRow.matches(text.trim())) add(index)
                if (!translationSource.matches(text.trim())) continue
                for ((selectorIndex, selectorRow) in topRows) {
                    val (selectorText, selector) = selectorRow
                    if (!translationSelector.matches(selectorText.trim())) continue
                    val gap = selector.left - source.right
                    val overlap = min(source.bottom, selector.bottom) - max(source.top, selector.top)
                    val rowHeight = min(source.height, selector.height)
                    if (gap in 0f..min(width * .12f, rowHeight * 4f) && overlap >= rowHeight * .5f) {
                        add(index)
                        add(selectorIndex)
                    }
                }
            }
        }
    }

    /** A remnant stuck to an overlay edge, such as a cut syllable or a missed 译. */
    fun gluedFragment(text: String, box: ReadingBox, masks: List<ReadingBox>, isReading: (String) -> Boolean): Boolean {
        if (masks.isEmpty()) return false
        val value = text.trim()
        if (value.isEmpty()) return masks.any { box.intersects(it) }
        if (isReading(value) || value.count { it.isLetter() } >= 5) return false
        return masks.any { box.intersects(it.inflate(2f)) }
    }
}

/**
 * follow: the same paragraph is still on the page. Keep its translation and move with its box.
 * update: a new translation arrived for that same paragraph.
 * live: the paragraph is visible but the note is still loading or explaining an error.
 * keep-covered: this page is unchanged and the card itself is likely hiding the paragraph. Do not call it a page turn.
 * departed: the original is not in the latest OCR result. Keep its note unanchored.
 */
internal fun cardMotion(
    sourceVisible: Boolean,
    shownTranslation: String?,
    shownExists: Boolean,
    matchedTranslation: String?,
    samePage: Boolean,
): String = when {
    sourceVisible && !matchedTranslation.isNullOrBlank() && matchedTranslation != shownTranslation -> "update"
    sourceVisible && !shownTranslation.isNullOrBlank() -> "follow"
    sourceVisible -> "live"
    shownExists && samePage -> "keep-covered"
    shownExists -> "departed"
    else -> "none"
}

/** Lines that are the overlay's own labels, not the book. */
internal val overlayLines = setOf(
    "译",
    "收起",
    "收起本段译文",
    "原文",
    "正在翻译此段…",
    "此段暂未译出。",
    "回语渡设置",
    "切换译文语言",
    "重试翻译",
    "原段已离开这一页",
    "原段未出现在当前视野",
    "当前画面暂未定位原段",
    "正在重新定位原段",
    "还停在原来的这一段",
)

internal fun isOverlayLine(text: String) = text.trim().trimEnd('。') in overlayLines || text.trim() in overlayLines

/** Host and instrumentation both call this. It does not need a device. */
internal fun verifyOverlayReadingRules() {
    verifyPendingPageComparison()
    val wide = ReadingBox(0f, 0f, 1200f, 1800f)
    val column = ReadingBox(80f, 240f, 460f, 360f)
    val beside = ReadingPlacement.card(column, ReadingBox(40f, 250f, 48f, 258f), 280f, 160f, wide, emptyList(), 8f)
    check(!beside.intersects(column) && beside.left >= column.right) { "The note covered the paragraph although the margin was open" }

    val phone = ReadingBox(0f, 40f, 400f, 800f)
    val full = ReadingBox(36f, 120f, 360f, 200f)
    val below = ReadingPlacement.card(full, ReadingBox(20f, 140f, 28f, 148f), 250f, 140f, phone, emptyList(), 8f)
    check(!below.intersects(full) && below.top >= full.bottom) { "A full-width paragraph should keep the note off its own lines" }

    val edge = firstLineTarget(column, wide, false, 18f, 20f, 16f, 6f)
    check(edge != null && edge.right <= column.left && edge.top == column.top && edge.height <= 28f && !edge.intersects(column))
    val tall = ReadingBox(80f, 100f, 460f, 520f)
    val atFirstLine = firstLineTarget(tall, wide, false, 18f, 22f, 16f, 6f)
    check(atFirstLine != null && atFirstLine.top == tall.top && atFirstLine.centerY < tall.centerY - 80f) {
        "A long paragraph got a handle at its middle"
    }
    val tight = firstLineTarget(ReadingBox(10f, 40f, 80f, 80f), ReadingBox(0f, 0f, 100f, 200f), false, 18f, 20f, 16f, 6f)
    check(tight == null) { "A hit area covered the text or the bezel" }
    val dense = firstLineHeights(List(12) { it * 16f }, desired = 22f, gap = 8f, minimum = 12f)
    check(dense.count { it > 0f } <= 2) { "Dense lines still produce a solid column of targets" }
    check(dense.zip(List(12) { it * 16f }).filter { it.first > 0f }.zipWithNext().all { (a, b) -> b.second >= a.second + a.first + 8f })
    check(clearOverlayWhenCaptureHidden(true).not() && clearOverlayWhenCaptureHidden(false))
    val lines = listOf(ReadingBox(40f, 100f, 280f, 122f), ReadingBox(48f, 136f, 240f, 158f))
    val wash = sourceWash(lines, 3f, 2f)
    check(wash.size == 2 && wash[0].bottom < wash[1].top) { "Line washes merged into one block" }
    check(wash[0].left >= 36f && wash[0].right <= 284f && wash[1].right <= 244f) { "The wash swallowed the margin" }
    val besideSheet = clearSheet(column, wide, 280f, 160f, 160f, 96f, 8f)
    check(besideSheet != null && besideSheet.left >= column.right && !besideSheet.intersects(column))
    val narrowPage = ReadingBox(0f, 40f, 360f, 800f)
    val narrowColumn = ReadingBox(16f, 180f, 344f, 260f)
    val belowSheet = clearSheet(narrowColumn, narrowPage, 166f, 220f, 140f, 80f, 8f)
    check(belowSheet != null && !belowSheet.intersects(narrowColumn) && belowSheet.width <= narrowPage.width * .5f) {
        "A narrow page still covered the English"
    }
    val packed = ReadingBox(8f, 48f, 350f, 760f)
    check(clearSheet(packed, narrowPage, 200f, 200f, 140f, 100f, 8f) == null)

    val followed = followCard(ReadingBox(500f, 200f, 780f, 360f), column, ReadingBox(column.left, column.top + 36f, column.right, column.bottom + 36f), wide)
    check(followed.top - 200f > 20f && !followed.intersects(ReadingBox(column.left, column.top + 36f, column.right, column.bottom + 36f)))

    check(cardMotion(true, "译文", true, null, true) == "follow")
    check(cardMotion(true, "译文", true, "新译文", true) == "update")
    check(cardMotion(true, null, true, null, true) == "live")
    check(cardMotion(false, "译文", true, null, true) == "keep-covered")
    check(cardMotion(false, "译文", true, null, false) == "departed")
    check(sourceRelated("Second paragraph.", "Second paragraph."))
    check(!sourceRelated("Second paragraph.", "Recycled id."))
    check(sameParagraphSource("Second paragraph.\nRead on.", " Second paragraph.  Read on. "))
    check(!sameParagraphSource("The same introductory line ends here.", "The same introductory line ends differently."))
    check(!sameParagraphSource("Dose: 10 mg", "Dose: 100 mg"))
    check(sharesPage(setOf("First paragraph.", "Second paragraph."), listOf("First paragraph.")))
    check(!sharesPage(setOf("First paragraph.", "Second paragraph."), listOf("Recycled id.")))

    check(OverlayGesture.isTap(2f, 3f, 8f) && !OverlayGesture.isTap(2f, 30f, 8f))
    check(isOverlayLine("译") && isOverlayLine("收起") && isOverlayLine("原段已离开这一页"))
    check(!isOverlayLine("Researchers maintain that consistent practice matters."))
    val mask = listOf(ReadingBox(0f, 0f, 40f, 20f))
    check(OcrNoise.wordBlocked(ReadingBox(30f, 8f, 70f, 24f), 1, mask))
    check(!OcrNoise.wordBlocked(ReadingBox(48f, 8f, 120f, 24f), 8, mask))
    check(OcrNoise.chromeCrumb("1X1à", ReadingBox(8f, 2f, 40f, 16f), 400) { false })
    check(!OcrNoise.chromeCrumb("Abstract", ReadingBox(8f, 2f, 80f, 16f), 400) { true })
    check(OcrNoise.gluedFragment("tion", ReadingBox(90f, 10f, 120f, 28f), listOf(ReadingBox(100f, 0f, 160f, 40f))) { false })
    check(!OcrNoise.gluedFragment("Researchers maintain that consistent practice matters.", ReadingBox(80f, 10f, 300f, 40f), listOf(ReadingBox(100f, 0f, 160f, 40f))) { true })
    check(OcrNoise.paperColor(listOf(0xFF111111.toInt(), 0xFFF7F4EA.toInt())) == 0xFFF7F4EA.toInt())
    check(OcrNoise.paperColor(listOf(0xFF101010.toInt())) == 0xFFFFFFFF.toInt())
    check(OcrNoise.chromeHeight(2400, 80f, 0.035f, 0.08f) in 80f..192f)
    check(OcrNoise.chromeHeight(400, 80f, 0.035f, 0.08f) <= 32f)
}

private fun verifyPendingPageComparison() {
    val original = ReadingCaptureFrame(900, 2100, 900, IntArray(100) { 120 })
    fun frame(at: Long, pixel: Int = 120, width: Int = 900) =
        ReadingCaptureFrame(width, 2100, at, IntArray(100) { pixel })

    val comparison = PendingPageComparison()
    val chosen = "zh|en|translation"
    val earlier = "en|zh|translation"
    comparison.waitFor(null, chosen, readyAt = 1240, expiresAt = 5500)
    check(!comparison.take(frame(1100), chosen, 1500, readable = true))
    check(!comparison.take(frame(1500), chosen, 1550, readable = false))
    check(comparison.take(frame(1500), chosen, 1600, readable = true))
    check(!comparison.take(frame(1500), chosen, 1700, readable = true)) { "An unpinned screen refresh reopened twice" }
    comparison.waitFor(null, chosen, readyAt = 1240, expiresAt = 5500)
    check(comparison.cancel() && !comparison.take(frame(1500), chosen, 1600, readable = true))
    val request = comparison.waitFor(original, chosen, readyAt = 1240, expiresAt = 5500)
    check(!comparison.observe(frame(1100, pixel = 220))) { "The closing menu displaced the requested page" }
    check(!comparison.take(frame(1100), chosen, 1400, readable = true))
    check(!comparison.take(frame(1400), chosen, 1500, readable = false) && comparison.waiting)
    check(comparison.take(frame(1500), chosen, 1600, readable = true))
    check(!comparison.take(frame(1500), chosen, 1600, readable = true) && !comparison.expire(request))

    comparison.waitFor(original, chosen, 1240, 5500)
    check(comparison.observe(frame(1400, pixel = 230)))
    check(!comparison.take(frame(1500), chosen, 1600, readable = true)) { "Returning from another screen reopened a canceled request" }

    comparison.waitFor(original, chosen, 1240, 5500)
    check(comparison.observe(frame(1400, width = 1200))) { "A resized capture reused the old screen's request" }

    comparison.waitFor(original, chosen, 1240, 5500)
    check(!comparison.take(frame(1400), earlier, 1500, readable = true))
    check(!comparison.waiting) { "An old direction retained an open request" }

    val timedOut = comparison.waitFor(original, chosen, 1240, 5500)
    check(!comparison.take(frame(1400), chosen, 5500, readable = true))
    check(comparison.expire(timedOut) && !comparison.waiting)
    val replaced = comparison.waitFor(original, earlier, 1240, 5500)
    comparison.waitFor(original, chosen, 1440, 5700)
    check(!comparison.expire(replaced) && comparison.waiting) { "An earlier deadline canceled the later request" }
    check(comparison.cancel() && !comparison.take(frame(1600), chosen, 1800, readable = true))
}
