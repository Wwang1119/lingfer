package com.wang.lingfer.screen

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Reading controls anchored to the floating button. */
internal class NativeReadingMenu(
    context: Context,
    initialOptions: ReadingOptions,
    paused: Boolean,
    words: List<WordHit>,
    onClose: () -> Unit,
    onPause: () -> Unit,
    onRefresh: () -> Unit,
    onStop: () -> Unit,
    onPreferences: (ReadingOptions) -> Unit,
    onWord: (WordHit) -> Unit,
    onPage: () -> Unit = {},
    paragraphs: List<PageParagraph> = emptyList(),
    onParagraph: (PageParagraph) -> Unit = {},
    error: String? = null,
    detectedLanguage: String? = null,
    openTargetLanguage: Boolean = false,
) : LinearLayout(context) {
    private fun dp(value: Int) = NativeReadingStyle.dp(context, value.toFloat())

    init {
        orientation = VERTICAL
        background = NativeReadingStyle.glass(context)
        clipToOutline = true
        setPadding(dp(12), dp(10), dp(12), dp(6))

        val heading = LinearLayout(context).apply { gravity = Gravity.CENTER_VERTICAL }
        val back = action("返回") {}.apply { visibility = GONE }
        val title = TextView(context).apply {
            textSize = 22f
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.END
            typeface = NativeReadingStyle.heading(context)
            setTextColor(NativeReadingStyle.ink)
            setPadding(dp(6), 0, 0, 0)
            if (android.os.Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
        }
        heading.addView(back, LayoutParams(-2, -2))
        heading.addView(title, LayoutParams(0, -2, 1f))
        heading.addView(action("关闭", callback = onClose), LayoutParams(-2, -2))
        addView(heading)

        val content = LinearLayout(context).apply {
            orientation = VERTICAL
            setPadding(dp(2), dp(4), dp(2), dp(4))
        }
        val scroll = ScrollView(context).apply { addView(content) }
        addView(scroll, LayoutParams(-1, 0, 1f))

        fun screen(name: String, parent: (() -> Unit)? = null) {
            title.text = name
            content.removeAllViews()
            scroll.scrollTo(0, 0)
            back.visibility = if (parent == null) GONE else VISIBLE
            back.setOnClickListener { parent?.invoke() }
        }

        fun note(value: String, color: Int = NativeReadingStyle.muted) {
            content.addView(TextView(context).apply {
                text = value
                textSize = 13f
                setTextColor(color)
                setPadding(dp(6), dp(4), dp(6), dp(12))
            })
        }

        fun option(label: String, selected: Boolean, callback: () -> Unit) {
            val mark = if (selected) "check" else null
            content.addView(action(label, trailing = mark, callback = callback).apply {
                isSelected = selected
                if (selected) background = NativeReadingStyle.control(context, NativeReadingStyle.tint)
            })
        }

        var options = initialOptions
        var errorMessage = error
        var contentCurrent = true
        lateinit var root: () -> Unit
        lateinit var languages: () -> Unit
        lateinit var modes: () -> Unit

        fun select(next: ReadingOptions) {
            if (next != options) {
                onPreferences(next)
                options = next
                errorMessage = null
                contentCurrent = false
            }
            root()
        }

        fun languageName(code: String) = ReadingOptions.languages[code] ?: code

        fun languageChoice(isSource: Boolean) {
            screen(if (isSource) "原文语言" else "译文语言", languages)
            val selected = if (isSource) options.source else options.target
            ReadingOptions.languages.forEach { (code, name) ->
                if (isSource || code != "auto") {
                    option(name, code == selected) {
                        select(options.withLanguage(isSource, code))
                        if (openTargetLanguage && !isSource) onPage()
                    }
                }
            }
        }

        languages = {
            screen("翻译语言", root)
            content.addView(action("原文 · ${languageName(options.source)}", trailing = "next") { languageChoice(true) })
            content.addView(action("译文 · ${languageName(options.target)}", trailing = "next") { languageChoice(false) })
        }
        modes = {
            screen("阅读方式", root)
            option("对照阅读", options.mode == "translation") {
                select(options.copy(mode = "translation"))
                onPage()
            }
            option("学习辅助", options.mode == "learning") { select(options.copy(mode = "learning")) }
            if (options.mode == "learning") {
                val scope = options.learningScope(detectedLanguage)
                content.addView(action("${scope.title} · ${scope.label}", trailing = "next") {
                    screen(scope.title, modes)
                    scope.choices.forEach { (key, label) ->
                        option(label, key == scope.value) { select(scope.select(options, key)) }
                    }
                })
            }
        }

        root = {
            screen("阅读菜单")
            val isTranslation = options.mode == "translation"
            val modeName = if (isTranslation) "对照阅读" else "学习辅助"
            val languagePair = "${languageName(options.source)} → ${languageName(options.target)}"
            content.addView(action("翻译语言 · $languagePair", trailing = "next", callback = languages))
            content.addView(action("阅读方式 · $modeName", trailing = "next", callback = modes))

            val currentError = errorMessage
            if (currentError != null) {
                note(currentError, if (currentError == NativeAiConsent.prompt) NativeReadingStyle.muted else NativeReadingStyle.warning)
            }

            if (!isTranslation) {
                content.addView(action("选段翻译", "book", "next") {
                    screen("选段翻译", root)
                    val available = if (contentCurrent) paragraphs else emptyList()
                    if (available.isEmpty()) note("当前页还没有识别到段落。")
                    for (paragraph in available) {
                        content.addView(action(paragraph.source, trailing = "next") { onParagraph(paragraph) }.apply {
                            maxLines = 3
                            ellipsize = android.text.TextUtils.TruncateAt.END
                        })
                        content.addView(NativeReadingStyle.divider(context))
                    }
                })
            }
            content.addView(action("查看本页对照", "book", "next", primary = isTranslation, callback = onPage))
            if (!isTranslation) {
                val available = if (contentCurrent) words else emptyList()
                val label = if (available.isEmpty()) "本页词卡" else "本页词卡 · ${available.size} 个"
                content.addView(action(label, trailing = "next") {
                    screen("本页词卡", root)
                    if (available.isEmpty()) note(errorMessage ?: "当前页暂无词卡。")
                    available.forEach { word ->
                        val meaning = word.annotation ?: MultilingualTranslator.compact(word.translation)
                        content.addView(action("${word.surface} · $meaning") { onWord(word) })
                    }
                })
            }
            content.addView(action("重新识别当前页", "refresh", callback = onRefresh))
            val pauseLabel = if (paused) "继续识别" else "暂停识别"
            val pauseIcon = if (paused) "play" else "pause"
            content.addView(action(pauseLabel, pauseIcon, callback = onPause))
        }
        if (openTargetLanguage) languageChoice(false) else root()
        addView(NativeReadingStyle.divider(context))
        addView(action("停止阅读", "stop", callback = onStop).apply {
            setTextColor(NativeReadingStyle.warning)
        })
    }

    private fun action(
        title: String,
        leading: String? = null,
        trailing: String? = null,
        primary: Boolean = false,
        callback: () -> Unit,
    ): Button {
        val iconColor = if (primary) Color.WHITE else NativeReadingStyle.accent
        fun icon(name: String, size: Int) = NativeReadingIcon(name, iconColor).apply {
            setBounds(0, 0, dp(size), dp(size))
        }

        return Button(context).apply {
            text = title
            textSize = 15f
            isAllCaps = false
            includeFontPadding = false
            gravity = Gravity.START or Gravity.CENTER_VERTICAL
            setTextColor(if (primary) Color.WHITE else NativeReadingStyle.ink)
            val fill = if (primary) NativeReadingStyle.deepAccent else Color.TRANSPARENT
            background = NativeReadingStyle.control(context, fill)
            stateListAnimator = null
            minHeight = dp(if (primary) 56 else 48)
            minimumHeight = minHeight
            minWidth = dp(48)
            minimumWidth = minWidth
            setPadding(dp(12), dp(8), dp(12), dp(8))
            setCompoundDrawablesRelative(leading?.let { icon(it, 20) }, null, trailing?.let { icon(it, 16) }, null)
            compoundDrawablePadding = dp(12)
            setOnClickListener { callback() }
        }
    }
}
