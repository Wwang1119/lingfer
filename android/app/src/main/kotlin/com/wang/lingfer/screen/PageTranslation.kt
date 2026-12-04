package com.wang.lingfer.screen

import android.content.Context
import android.view.Gravity
import android.view.View
import android.widget.*
import org.json.JSONObject

data class PageParagraph(val id:String,val source:String,val translation:String?=null) {
    fun nativeMap():Map<String,Any?> = mapOf("id" to id,"source" to source,"translation" to translation)
    fun json()=JSONObject().put("id",id).put("source",source).put("translation",translation ?: JSONObject.NULL)
}

internal class NativePageTranslationPanel(
    context: Context,
    private val onClose: () -> Unit,
    private val onRetry: () -> Unit,
    private val onStop: () -> Unit,
    private val onChooseTargetLanguage: () -> Unit = {},
    title: String = "整页对照",
    private var maxPanelHeight: Int? = null,
    snapshotLabel: String? = null,
    onReadCurrentScreen: (() -> Unit)? = null,
    private val onOpenReaderApp: (() -> Unit)? = null,
) : LinearLayout(context) {
    private data class ParagraphRow(val paragraphId: String, val original: Boolean)
    private data class ScrollAnchor(val row: ParagraphRow, val offset: Int)
    private val paragraphRows = linkedMapOf<ParagraphRow, TextView>()
    private var pendingAnchor: ScrollAnchor? = null
    private val content = LinearLayout(context).apply { orientation = VERTICAL }
    private val scroll = ScrollView(context).apply { addView(content) }
    private fun dp(value: Int) = NativeReadingStyle.dp(context, value.toFloat())

    init {
        orientation = VERTICAL
        background = NativeReadingStyle.glass(context)
        clipToOutline = true
        val heading = LinearLayout(context).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(20), dp(5), dp(8), dp(2))
        }
        heading.addView(TextView(context).apply {
            text = title
            textSize = 22f
            typeface = NativeReadingStyle.heading(context)
            setTextColor(NativeReadingStyle.ink)
            if (android.os.Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
        }, LayoutParams(0, -2, 1f))
        heading.addView(action("关闭面板", onClose))
        addView(heading)
        snapshotLabel?.let { source ->
            val row = LinearLayout(context).apply {
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(20), 0, dp(8), 0)
            }
            row.addView(label(source, 13f, true), LayoutParams(0, -2, 1f))
            onReadCurrentScreen?.let { row.addView(action("读取当前屏", it)) }
            addView(row)
        }
        addView(scroll, LayoutParams(-1, 0, 1f))
        addView(NativeReadingStyle.divider(context))
        addView(action("停止阅读", onStop).apply { setTextColor(NativeReadingStyle.warning) })
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val limit = maxPanelHeight ?: return super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        val available = if (MeasureSpec.getMode(heightMeasureSpec) == MeasureSpec.UNSPECIFIED) limit
            else minOf(limit, MeasureSpec.getSize(heightMeasureSpec))
        super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(available, MeasureSpec.AT_MOST))
    }

    fun limitHeight(height: Int) {
        if (maxPanelHeight == height) return
        maxPanelHeight = height
        requestLayout()
    }

    private fun rowTop(row: TextView) = (row.parent as View).top + row.top

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        super.onLayout(changed, l, t, r, b)
        val anchor = pendingAnchor ?: return
        pendingAnchor = null
        paragraphRows[anchor.row]?.let { scroll.scrollTo(0, rowTop(it) + anchor.offset) }
    }

    fun show(parts: List<PageParagraph>, loading: Boolean, error: String?) {
        // New translations grow above the original. Keep the same line under the reader's eye.
        if (scroll.scrollY > 0 && pendingAnchor == null) {
            val first = paragraphRows.entries.firstOrNull { (_, row) -> rowTop(row) + row.height > scroll.scrollY }
            if (first != null) pendingAnchor = ScrollAnchor(first.key, scroll.scrollY - rowTop(first.value))
        }
        paragraphRows.clear()
        content.removeAllViews()
        content.setPadding(dp(16), dp(2), dp(16), dp(12))
        val translated = parts.count { it.translation != null }
        val status = if (loading) "正在翻译" else "已翻译"
        if (parts.isNotEmpty()) content.addView(label("$status $translated / ${parts.size} 段", 13f, true))
        if (loading) {
            val progress = ProgressBar(context, null, android.R.attr.progressBarStyleHorizontal).apply {
                isIndeterminate = translated == 0
                max = parts.size.coerceAtLeast(1)
                this.progress = translated
                val accent = android.content.res.ColorStateList.valueOf(NativeReadingStyle.accent)
                indeterminateTintList = accent
                progressTintList = accent
                progressBackgroundTintList = android.content.res.ColorStateList.valueOf(NativeReadingStyle.tint)
            }
            content.addView(progress, LayoutParams(-1, dp(4)).apply { bottomMargin = dp(10) })
        }
        if (error == NativeAiConsent.prompt) {
            content.addView(label(error, 15f, true))
            onOpenReaderApp?.let { content.addView(action("打开语渡", it)) }
        } else if (error != null) {
            content.addView(label(error, 15f, false).apply { setTextColor(NativeReadingStyle.warning) })
            val recovery = if (error.contains("相同语言")) {
                action("切换译文语言", onChooseTargetLanguage)
            } else {
                action("重试未完成段落", onRetry)
            }
            content.addView(recovery)
        }
        if (parts.isEmpty() && !loading && error == null) {
            content.addView(label("当前屏没有识别到可读正文。请停在 PDF 的文字区域，再次识别。", 16f, true))
            content.addView(action("重新识别当前屏", onRetry))
        }
        parts.forEach { part ->
            val pair = LinearLayout(context).apply {
                orientation = VERTICAL
                background = NativeReadingStyle.surface(context, 16f)
                setPadding(dp(14), dp(4), dp(14), dp(6))
            }
            val target = label(part.translation ?: if (loading) "等待译文…" else "尚未翻译", 17f, true).apply {
                if (part.translation != null) setTextColor(NativeReadingStyle.accent)
            }
            val original = label(part.source, 16f, false).apply { typeface = android.graphics.Typeface.SERIF }
            paragraphRows[ParagraphRow(part.id, original = false)] = target
            paragraphRows[ParagraphRow(part.id, original = true)] = original
            pair.addView(target)
            pair.addView(NativeReadingStyle.divider(context))
            pair.addView(original)
            content.addView(pair, LayoutParams(-1, -2).apply { bottomMargin = dp(8) })
        }
    }

    private fun label(value: String, size: Float, muted: Boolean) = TextView(context).apply {
        text = value
        textSize = size
        setTextColor(if (muted) NativeReadingStyle.muted else NativeReadingStyle.ink)
        setLineSpacing(dp(5).toFloat(), 1f)
        setPadding(0, dp(8), 0, dp(8))
        setTextIsSelectable(true)
    }

    private fun action(value: String, callback: () -> Unit) = Button(context).apply {
        text = value
        textSize = 14f
        isAllCaps = false
        includeFontPadding = false
        gravity = Gravity.CENTER
        minimumHeight = dp(48)
        minHeight = dp(48)
        minWidth = dp(48)
        stateListAnimator = null
        setTextColor(NativeReadingStyle.accent)
        background = NativeReadingStyle.control(context)
        setOnClickListener { callback() }
    }
}
