package com.wang.lingfer.screen

import android.app.Activity
import android.app.Instrumentation
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Rect
import android.widget.ScrollView
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.ImageButton
import android.widget.TextView
import java.io.File

/** Runs the real native component with fixed display states; no service or store changes. */
class NativePanelUiInstrumentation : Instrumentation() {
    override fun onCreate(arguments: Bundle?) { super.onCreate(arguments); start() }
    override fun onStart() {
        val output=Bundle()
        try {
            val mixed="打开多个标签页即可同时访问不同网页\nThe evidence reveals a subtle distinction. Consider the essential argument before reaching a conclusion. A reliable method can improve your understanding."
            check(!NativeOcrEngine.languageSample(mixed).contains("打开")) {"Browser chrome dominated the article language sample"}
            check(NativeOcrEngine.languageSample("这是一篇中文小说，人物正在讨论下一步计划。").contains("中文小说"))
            verifyOverlayReadingRules()
            verifyPdfShareIntents(targetContext)
            verifyResumeSnapshot()
            verifyOcrOverlayIsolation()
            verifyBrowserTranslationBar()
            verifyBrowserAddressToolbar()
            verifySingleColumnReadingOrder()
            verifyFloatingPanelPlacement()
            verifyAnnotationGeometry()
            verifyWordAnnotations()
            verifyOnMain { verifyParagraphAnnotations(targetContext) }
            verifyTranslationReuse()
            verifyFullPageTranslation()
            verifyScreenReadingDirections()
            verifySelectedParagraph()
            verifyAiConsent()
            verifyMenuNavigation()
            startActivitySync(Intent().setClassName(targetContext.packageName,"com.wang.lingfer.MainActivity").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            val cases=listOf(Triple(320,568,1f),Triple(320,568,1.8f),Triple(829,320,1f))
            cases.forEachIndexed { index, case -> runCase(index,case.first,case.second,case.third) }
            output.putString("stream","\nNative panel: 3 viewport/font cases passed; source retention, loading/error/retry, bookmark and scope callbacks verified.\n")
            finish(Activity.RESULT_OK,output)
        } catch(error:Throwable) {
            output.putString("stream","\nNative panel test failed: ${error.stackTraceToString()}\n")
            finish(Activity.RESULT_CANCELED,output)
        }
    }
    private fun verifyOnMain(action: () -> Unit) {
        var failure: Throwable? = null
        runOnMainSync { failure = runCatching(action).exceptionOrNull() }
        failure?.let { throw it }
    }

    private fun verifyOcrOverlayIsolation() {
        val source = Bitmap.createBitmap(240, 120, Bitmap.Config.ARGB_8888)
        source.eraseColor(android.graphics.Color.BLACK)
        val card = android.graphics.RectF(80f, 20f, 220f, 100f)
        val rail = android.graphics.RectF(0f, 30f, 12f, 44f)
        val masked = NativeOcrEngine.maskOverlayPixels(source, listOf(card, rail))
        check(masked.getPixel(81, 21) == android.graphics.Color.WHITE &&
            masked.getPixel(219, 99) == android.graphics.Color.WHITE &&
            masked.getPixel(3, 32) == android.graphics.Color.WHITE &&
            masked.getPixel(50, 55) == android.graphics.Color.BLACK) { "OCR input includes an owned window or removed visible paper" }
        masked.recycle()
        val cream = android.graphics.Color.rgb(250, 249, 244)
        val paper = Bitmap.createBitmap(80, 60, Bitmap.Config.ARGB_8888)
        paper.eraseColor(cream)
        paper.setPixel(20, 20, android.graphics.Color.BLACK)
        paper.setPixel(12, 20, android.graphics.Color.BLACK)
        val painted = NativeOcrEngine.maskOverlayPixels(paper, listOf(android.graphics.RectF(16f, 16f, 28f, 28f)), 6f)
        check(painted.getPixel(20, 20) == cream && painted.getPixel(12, 20) == cream) {
            "Overlay ink or a glyph glued to the card edge survived the mask"
        }
        check(painted.getPixel(70, 50) == cream)
        painted.recycle()
        val crumb = OcrLine("c", "1X1à", android.graphics.RectF(8f, 2f, 42f, 16f), 0,
            listOf(OcrWord("1X1à", android.graphics.RectF(8f, 2f, 42f, 16f), 0, 4)))
        val button = OcrLine("d", "收起", android.graphics.RectF(40f, 80f, 70f, 98f), 5, emptyList())
        val mark = OcrLine("m", "译", android.graphics.RectF(4f, 120f, 18f, 140f), 8, emptyList())
        val glued = OcrLine("g", "tion", android.graphics.RectF(90f, 40f, 130f, 58f), 10,
            listOf(OcrWord("tion", android.graphics.RectF(90f, 40f, 130f, 58f), 10, 14)))
        val prose = "Researchers maintain that consistent practice matters."
        val body = OcrLine("p", prose, android.graphics.RectF(40f, 180f, 300f, 210f), 20, emptyList())
        val practiceAt = prose.indexOf("practice")
        val crossed = OcrLine("x", prose, android.graphics.RectF(80f, 36f, 300f, 64f), 80,
            listOf(OcrWord("practice", android.graphics.RectF(96f, 36f, 150f, 64f), 80 + practiceAt, 80 + practiceAt + "practice".length)))
        val cleaned = OcrPage.suppressOverlayNoise(
            listOf(crumb, button, mark, glued, body, crossed), 320, 400,
            listOf(android.graphics.RectF(100f, 30f, 160f, 70f)), screenChrome = true,
        )
        check(cleaned.map { it.id } == listOf("p", "x")) { "Overlay text or a status crumb stayed in the page: ${cleaned.map { it.text }}" }
        check(!cleaned.single { it.id == "x" }.text.contains("practice"))
        listOf("K", "Lib", "4/15", "4", "译", "x = 3").forEach { check(!OcrPage.isReadingParagraph(it)) }
        listOf("Abstract", "3 Model Architecture", "注意力机制", "In practice, we compute the attention function").forEach {
            check(OcrPage.isReadingParagraph(it))
        }
        val paragraphText = "In practice, we compute the attention function on a set of queries."
        val rows = listOf("Introduction" to 20f, "Linear" to 200f, "SoftMax" to 240f, "MatMul" to 290f,
            paragraphText to 20f, paragraphText to 20f, paragraphText to 20f).mapIndexed { i, (text, left) ->
            val y = if (i in 1..3) 40f else i * 32f
            OcrLine("l$i", text, android.graphics.RectF(left, y, if (i >= 4) 390f else left + 55, y + 16),
                0, emptyList(), "b$i")
        }
        val paragraphs = OcrPage(rows, 400, 400).readingParagraphs
        check(paragraphs.map { it.source } == listOf("Introduction", paragraphText, paragraphText, paragraphText)) { "Diagram labels entered paragraph translation" }
    }

    private fun verifyBrowserTranslationBar() {
        // Use the proportions of Edge's two controls on the Fold5 capture.
        val source = OcrLine("source", "英语", android.graphics.RectF(316f, 135f, 353f, 153f), 0, emptyList())
        val target = OcrLine("target", "中文(简体中文)v", android.graphics.RectF(410f, 135f, 550f, 154f), 3, emptyList())
        val proseStart = target.start + target.text.length + 1
        val prose = OcrLine("prose", "English readers may choose to keep the original.",
            android.graphics.RectF(30f, 187f, 790f, 211f), proseStart,
            listOf(OcrWord("English", android.graphics.RectF(30f, 187f, 114f, 211f), proseStart, proseStart + 7)))
        fun clean(lines: List<OcrLine>, screen: Boolean = true) =
            OcrPage.suppressOverlayNoise(lines, 1000, 1074, emptyList(), screen)

        val page = OcrPage(OcrPage.indexParagraphs(clean(listOf(source, target, prose))), 1000, 1074)
        check(page.readingParagraphs.map { it.source } == listOf(prose.text)) {
            "Edge translation controls entered page translation"
        }
        val firstWord = page.words.single()
        check(page.lines.single().start == 0 && page.text.substring(firstWord.start, firstWord.end) == "English") {
            "Removing browser chrome broke text anchors"
        }
        val merged = target.copy(text = "英语 → 中文（简体中文）⌄",
            box = android.graphics.RectF(316f, 135f, 550f, 154f))
        check(clean(listOf(merged, prose)) == listOf(prose))
        check(clean(listOf(source, prose)) == listOf(source, prose)) { "A standalone language heading was removed" }
        check(clean(listOf(target, prose)) == listOf(target, prose)) { "An unpaired label was removed" }
        val sameRowProse = prose.copy(box = android.graphics.RectF(562f, 136f, 990f, 154f))
        check(clean(listOf(source, target, sameRowProse)) == listOf(sameRowProse)) { "Prose beside the controls was removed" }
        val inlineProse = merged.copy(text = "${merged.text} English readers may keep the original.")
        check(clean(listOf(inlineProse)) == listOf(inlineProse)) { "Prose merged into an OCR line was removed" }
        val documentLabel = target.copy(text = "中文（简体中文）")
        check(clean(listOf(source, documentLabel)) == listOf(source, documentLabel)) { "Parallel document headings were removed" }
        val lowerLabel = target.copy(box = android.graphics.RectF(target.box).apply { offset(0f, 30f) })
        check(clean(listOf(source, lowerLabel)) == listOf(source, lowerLabel)) { "Different rows were treated as a toolbar" }
        val middleOfPage = listOf(source, target).map { line ->
            line.copy(box = android.graphics.RectF(line.box).apply { offset(0f, 300f) })
        }
        check(clean(middleOfPage) == middleOfPage) { "Text below the toolbar band was removed" }
        check(clean(listOf(source, target), screen = false) == listOf(source, target)) { "Image OCR lost document text" }
    }

    private fun verifyBrowserAddressToolbar() {
        // Match the Fold5 Edge screenshot's centered address and right-hand chat
        // control. Approximate the cropped tab row using the adjacent-bar fixture.
        fun line(id: String, text: String, x: Float, y: Float, right: Float, height: Float = 20f) =
            OcrLine(id, text, android.graphics.RectF(x, y, right, y + height), 0, emptyList())
        val tabs = listOf(
            line("tab1", "Alice", 80f, 65f, 125f),
            line("tab2", "Alice", 260f, 66f, 305f),
            line("tab3", "D渡船", 435f, 64f, 495f),
        )
        val address = line("address", "127.0.0.1:28823/zh.htı", 351f, 115f, 559f, 22f)
        val chat = line("chat", "聊天", 918f, 116f, 958f)
        val heading = line("heading", "渡船时刻", 36f, 190f, 182f, 32f)
        val prose = line("prose", "河面上的渡船载着十二辆自行车，远处开始下雨。", 36f, 246f, 750f, 31f)
        val original = tabs + listOf(address, chat, heading, prose)
        fun clean(lines: List<OcrLine>, screen: Boolean = true) =
            OcrPage.suppressOverlayNoise(lines, 1000, 1074, emptyList(), screen)

        val withAnchor = heading.copy(start = 96, words = listOf(OcrWord("渡船", heading.box, 96, 98)))
        val page = OcrPage(OcrPage.indexParagraphs(clean(tabs + listOf(address, chat, withAnchor, prose))), 1000, 1074)
        check(page.lines.map { it.id } == listOf("heading", "prose"))
        val firstWord = page.words.single()
        check(firstWord.start == 0 && page.text.substring(firstWord.start, firstWord.end) == "渡船")

        // A clipped address and repeated, spaced tabs corroborate the layout
        // when the Edge action cannot be recognized.
        val clipped = address.copy(text = "127.0.0.1:28823/zh.ht…")
        check(clean(tabs + listOf(clipped, heading)) == listOf(heading))
        check(clean(original, screen = false) == original)
        check(clean(listOf(address, chat, heading)) == listOf(address, chat, heading))

        val pdfHeadings = listOf(tabs.first(), tabs.last())
        val printed = pdfHeadings + listOf(address, heading, prose)
        check(clean(printed) == printed) { "An ordinary PDF line containing a printed URL was removed" }
        val publicUrl = address.copy(text = "https://example.com/references")
        val publicDocument = tabs + listOf(publicUrl, heading, prose)
        check(clean(publicDocument) == publicDocument) { "A printed link and column titles were mistaken for Edge" }
        check(clean(tabs + listOf(publicUrl, chat, heading)) == listOf(heading))
        val bareUrl = address.copy(text = "m.example.co.uk/articles/ferry")
        check(clean(tabs + listOf(bareUrl, chat, heading)) == listOf(heading))
        val barePrinted = tabs + listOf(bareUrl, heading, prose)
        check(clean(barePrinted) == barePrinted) { "A full printed URL without a scheme was removed" }
        val publicClipped = bareUrl.copy(text = "m.example.co.uk/articles/fe…")
        check(clean(tabs + listOf(publicClipped, heading)) == listOf(heading))
        check(clean(pdfHeadings + listOf(publicClipped, heading)) == pdfHeadings + listOf(publicClipped, heading))

        val sameRowProse = line("sidebar", "Readers may consult the original document for more detail.",
            615f, 116f, 880f, 21f)
        check(clean(original + sameRowProse) == listOf(heading, prose, sameRowProse))
        val titleBelow = tabs.last().copy(box = android.graphics.RectF(35f, 170f, 115f, 191f))
        check(clean(tabs.take(2) + listOf(address, chat, titleBelow, prose)) == listOf(titleBelow, prose))

        // Expanded Fold5 address row with no readable tab title above it.
        val foldAddress = line("foldAddress", "127.0.0.1:28823/en.htı", 623f, 247f, 1016f, 37f)
        val foldChat = line("foldChat", "聊天", 1568f, 236f, 1739f, 48f)
        val refresh = line("refresh", "C", 1158f, 239f, 1245f, 45f)
        val tabCount = line("tabCount", "12", 1338f, 250f, 1370f, 28f)
        // ML Kit read the live toolbar's three-line menu as 三.
        val menu = line("menu", "三", 1453f, 244f, 1499f, 37f)
        val foldHeading = line("foldTitle", "The Morning Ferry", 62f, 441f, 679f, 73f)
        fun cleanFold(lines: List<OcrLine>, screen: Boolean = true) =
            OcrPage.suppressOverlayNoise(lines, 1812, 2176, emptyList(), screen)

        val foldToolbar = listOf(menu, foldAddress, foldChat, foldHeading)
        check(cleanFold(foldToolbar) == listOf(foldHeading)) { "The single Edge address row entered the article" }
        val singleRowPublic = listOf(foldAddress.copy(text = bareUrl.text), tabCount,
            foldChat.copy(text = "• Copilot"), foldHeading)
        check(cleanFold(singleRowPublic) == listOf(foldHeading))
        check(cleanFold(foldToolbar, screen = false) == foldToolbar)

        val reference = foldAddress.copy(text = publicUrl.text)
        val printedWithAction = listOf(reference, foldChat, foldHeading)
        check(cleanFold(printedWithAction) == printedWithAction)
        val printedWithCount = listOf(reference, tabCount, foldHeading)
        check(cleanFold(printedWithCount) == printedWithCount)
        val otherRow = listOf(reference, refresh.copy(box = android.graphics.RectF(1158f, 305f, 1245f, 350f)),
            foldChat, foldHeading)
        check(cleanFold(otherRow) == otherRow) { "A nearby PDF label was treated as an address control" }
        val leftOfLink = listOf(reference, refresh.copy(box = android.graphics.RectF(500f, 239f, 587f, 284f)), foldChat, foldHeading)
        check(cleanFold(leftOfLink) == leftOfLink)

        val shortControls = listOf(line("tabFragment", "A", 82f, 169f, 110f, 26f),
            line("closeTab", "×", 431f, 169f, 457f, 25f), line("newTab", "+", 820f, 170f, 851f, 26f))
        check(cleanFold(shortControls + printedWithAction) == listOf(foldHeading))
        val twoControls = shortControls.takeLast(2) + printedWithAction
        check(cleanFold(twoControls) == twoControls)
        val printedColumns = shortControls.zip(listOf("卷", "篇", "表")) { item, label -> item.copy(text = label) } + printedWithAction
        check(cleanFold(printedColumns) == printedColumns) { "A printed URL with column headings was removed" }
    }

    private fun verifySingleColumnReadingOrder() {
        fun row(id: String, text: String, x: Float, y: Float, width: Float, height: Float) =
            OcrLine(id, text, android.graphics.RectF(x, y, x + width, y + height), 0, emptyList())
        fun withWord(line: OcrLine, word: String, left: Float, right: Float): OcrLine {
            val start = line.text.indexOf(word)
            val box = android.graphics.RectF(left, line.box.top, right, line.box.bottom)
            return line.copy(words = listOf(OcrWord(word, box, start, start + word.length)))
        }
        fun page(rows: List<OcrLine>, screen: Boolean = true): OcrPage {
            var offset = 0
            val raw = rows.map { line ->
                val words = line.words.map { it.copy(start = it.start + offset, end = it.end + offset) }
                line.copy(start = offset, words = words).also { offset += line.text.length + 1 }
            }
            return OcrPage.fromLines(raw, 1812, 2176, emptyList(), screen)
        }

        // Public Fold5 Edge article: measured line boxes in page coordinates,
        // with the short wrap rows occurring before their heads in the ML Kit result.
        val title = withWord(row("title", "The Morning Ferry", 62f, 441f, 617f, 73f), "Ferry", 498f, 679f)
        val first = withWord(row("first", "At seven in the morning, the first ferry leaves the north bank carrying",
            64f, 610f, 1661f, 63f), "ferry", 850f, 981f)
        val firstTail = row("firstTail", "twelve bicycles.", 61f, 705f, 395f, 64f)
        val second = row("second", "The captain watches the river and tells the passengers it may rain", 62f, 862f, 1599f, 56f)
        val secondTail = row("secondTail", "this afternoon.", 61f, 953f, 367f, 58f)
        val third = row("third", "When fog covers the water, the boat waits beside the dock.", 67f, 1109f, 1433f, 59f)
        val address = row("address", "127.0.0.1:28823/en.htı", 623f, 247f, 393f, 37f)
        val chat = row("chat", "聊天", 1568f, 236f, 171f, 48f)
        val tabs = listOf(row("tabA", "Alice", 82f, 178f, 101f, 33f), row("tabB", "渡船", 360f, 178f, 91f, 33f))
        val scrambled = tabs + listOf(title, firstTail, address, secondTail, chat, first, second, third)
        val result = page(scrambled)
        val firstParagraph = "${first.text} ${firstTail.text}"
        val secondParagraph = "${second.text} ${secondTail.text}"
        check(result.lines.map { it.id } == listOf(title, first, firstTail, second, secondTail, third).map { it.id })
        check(result.readingParagraphs.map { it.source } == listOf(title.text, firstParagraph, secondParagraph, third.text)) {
            "Reordered screen OCR lost the heading or a wrapped paragraph: ${result.readingParagraphs}"
        }

        val selected = result.words.single { it.text == "ferry" }
        check(selected.start > result.text.indexOf("Ferry"))
        check(result.text.substring(selected.start, selected.end) == "ferry")
        val hit = WordHit("ferry", "ferry", "渡船", emptySet(), firstParagraph,
            sourceStart = selected.start, sourceEnd = selected.end)
        check(result.paragraphFor(hit)?.source == firstParagraph)
        val anchor = checkNotNull(result.anchor(hit))
        val originalBox = first.words.single().box
        check(anchor.left == originalBox.left && anchor.top == originalBox.top &&
            anchor.right == originalBox.right && anchor.bottom == originalBox.bottom) {
            "The repeated word moved to the heading after the OCR offsets were rebuilt"
        }

        check(page(scrambled, screen = false).lines.map { it.id } == scrambled.map { it.id })
        val leftColumn = listOf(first, firstTail, second, secondTail, third).map {
            it.copy(box = android.graphics.RectF(it.box.left, it.box.top, 785f, it.box.bottom), words = emptyList())
        }
        val rightColumn = listOf(row("rightA", "Timetable notes", 960f, 610f, 365f, 62f),
            row("rightB", "Local fares", 960f, 705f, 350f, 64f))
        val columns = leftColumn + rightColumn
        check(page(columns).lines.map { it.id } == columns.map { it.id }) { "Two columns were interleaved" }
        val staggered = leftColumn + row("aside", "Weekend trips", 960f, 787f, 361f, 47f)
        check(page(staggered).lines.map { it.id } == staggered.map { it.id }) { "A staggered second column was interleaved" }
    }

    private fun verifyAnnotationGeometry() {
        val first=OcrWord("坚",android.graphics.RectF(40f,100f,62f,130f),0,1)
        val second=OcrWord("持",android.graphics.RectF(64f,94f,86f,128f),1,2)
        val wrapped=OcrWord("阅",android.graphics.RectF(40f,150f,62f,180f),3,4)
        val page=OcrPage(listOf(OcrLine("s0","坚持",android.graphics.RectF(40f,94f,86f,130f),0,listOf(first,second)),OcrLine("s1","阅",wrapped.box,3,listOf(wrapped))),300,500,"zh")
        val hit=WordHit("read","坚持\n阅","read",emptySet(),"坚持阅读",sourceStart=0,sourceEnd=4)
        val coordinates = AnnotationCoordinates(300, 500, Rect(0, 0, 300, 500))
        val runs = AnnotationGeometry.wordRuns(page, hit, coordinates, 3f)
        check(runs == listOf(android.graphics.RectF(40f, 94f, 86f, 130f), wrapped.box)) {
            "A wrapped phrase must have independent underlines on its two lines"
        }
        check(AnnotationGeometry.wordRuns(page, hit.copy(sourceStart = 1), coordinates, 3f).isEmpty()) {
            "An outdated OCR offset must not underline different text"
        }
        check(AnnotationLayout.place(android.graphics.RectF(100f,100f,150f,130f),44f,25f,android.graphics.RectF(0f,0f,1000f,1000f),listOf(android.graphics.RectF(45f,60f,210f,165f)),emptyList(),3f)==null) {"A meaning label drifted away to a page edge"}
        val background=Bitmap.createBitmap(100,100,Bitmap.Config.ARGB_8888).apply {eraseColor(android.graphics.Color.WHITE)}
        val plate=GlassDrawable(NativeGlassBackdrop.sample(background,android.graphics.RectF(0f,0f,100f,100f)),12f).apply {setBounds(0,0,100,100)}
        val firstFrame=Bitmap.createBitmap(100,100,Bitmap.Config.ARGB_8888)
        val secondFrame=Bitmap.createBitmap(100,100,Bitmap.Config.ARGB_8888)
        plate.draw(android.graphics.Canvas(firstFrame));plate.draw(android.graphics.Canvas(secondFrame))
        check(firstFrame.getPixel(50,50)==secondFrame.getPixel(50,50) && android.graphics.Color.alpha(secondFrame.getPixel(50,50))==255) {"Glass material changed opacity after a redraw"}
        plate.release();background.recycle();firstFrame.recycle();secondFrame.recycle()
        verifyOnMain {
            val orb=NativeFloatingOrb(targetContext)
            val size=NativeReadingStyle.dp(targetContext,48f)
            orb.layout(0,0,size,size)
            listOf("渡","…","Ⅱ","重试").forEach { state ->
                orb.text=state
                val bitmap=Bitmap.createBitmap(size,size,Bitmap.Config.ARGB_8888)
                orb.draw(android.graphics.Canvas(bitmap))
                check(android.graphics.Color.alpha(bitmap.getPixel(0,0))==0) {"Orb corners are not transparent"}
                check(android.graphics.Color.alpha(bitmap.getPixel(size/2,size/2))>0) {"Orb centre was not drawn"}
                bitmap.recycle()
            }
        }
    }
    private fun verifyWordAnnotations() {
        verifyOnMain {
            val display = Rect(0, 0, 1080, 2400)
            val available = Rect(0, 0, 1080, 2280)
            val candidates = listOf(display, available, Rect(0, 72, 1080, 2280))
            check(AnnotationGeometry.viewport(1080, 2400, candidates) == display)
            check(AnnotationGeometry.viewport(1080, 2280, candidates) == available)
            check(AnnotationGeometry.viewport(1080, 2208, candidates)?.top == 72)
            check(AnnotationGeometry.viewport(540, 1200, candidates) == null)
            val coordinates = AnnotationCoordinates(540, 1104, candidates.last())
            val ocr = android.graphics.RectF(28f, 884f, 68f, 914f)
            val overlay = coordinates.toScreen(ocr)
            check(overlay == android.graphics.RectF(56f, 1840f, 136f, 1900f) && coordinates.toCapture(overlay) == ocr)
            val context = targetContext
            val system = context.getSystemService(android.content.Context.WINDOW_SERVICE) as WindowManager
            val added = mutableMapOf<View, WindowManager.LayoutParams>()
            val windows = object : WindowManager by system {
                override fun addView(view: View, params: ViewGroup.LayoutParams) {
                    added[view] = params as WindowManager.LayoutParams
                }
                override fun removeView(view: View) { added.remove(view) }
            }
            val selected = mutableListOf<WordHit>()
            val annotations = GlassAnnotations(context, windows, selected::add)
            val box = android.graphics.RectF(160f, 240f, 252f, 267f)
            val first = OcrWord("maintain", box, 0, 8)
            val hit = WordHit("maintain", "maintain", "维持", emptySet(), "We maintain a habit.", sourceStart = 0, sourceEnd = 8)
            val adjacent = OcrWord("other", android.graphics.RectF(5f, 5f, 395f, 595f), 9, 14)
            val row = android.graphics.RectF(155f, 239f, 350f, 270f)
            val viewport = Rect(0, 0, 400, 600)
            fun page(words: List<OcrWord>) = OcrPage(listOf(OcrLine("s0", "maintain other", row, 0, words)), 400, 600, "en")
            val frame = Bitmap.createBitmap(400, 600, Bitmap.Config.ARGB_8888)
            try {
                for (palette in AnnotationPalette.values()) {
                    frame.eraseColor(if (palette == AnnotationPalette.LIGHT) android.graphics.Color.WHITE else android.graphics.Color.BLACK)
                    annotations.show(page(listOf(first)), listOf(hit), frame, screenArea = viewport)
                    check(added.keys.none { it is TextView }) { "A paper chip was drawn on the word" }
                    check(annotations.regions.isEmpty()) { "A resting underline was treated as page text to mask" }
                    val mark = added.keys.filterIsInstance<AnnotationWordUnderline>().single()
                    val params = added.getValue(mark)
                    check(params.x == box.left.toInt() && params.x + params.width == box.right.toInt()) {
                        "Underline width must match the actual OCR word"
                    }
                    val density = context.resources.displayMetrics.density
                    check(params.y >= box.bottom.toInt() - 1 && params.height <= kotlin.math.ceil(density * 12f).toInt()) {
                        "The word window still covers the glyphs"
                    }
                    fun inkOf(armed: Boolean): Bitmap {
                        mark.armed = armed
                        mark.layout(0, 0, params.width, params.height)
                        val drawing = Bitmap.createBitmap(params.width, params.height, Bitmap.Config.ARGB_8888)
                        mark.draw(android.graphics.Canvas(drawing))
                        return drawing
                    }
                    val resting = inkOf(false)
                    check((0 until resting.width).all { x -> (0 until resting.height).all { y -> resting.getPixel(x, y) == 0 } }) {
                        "The word underline is visible before the reader asks"
                    }
                    resting.recycle()
                    val drawing = inkOf(true)
                    check(params.flags and OVERLAY_FLAG_SLIPPERY != 0)
                    selected.clear()
                    val drag = android.view.MotionEvent.obtain(0, 0, android.view.MotionEvent.ACTION_DOWN, 4f, 2f, 0)
                    val move = android.view.MotionEvent.obtain(0, 30, android.view.MotionEvent.ACTION_MOVE, 4f, 2f + density * 30f, 0)
                    val up = android.view.MotionEvent.obtain(0, 60, android.view.MotionEvent.ACTION_UP, 4f, 2f + density * 30f, 0)
                    mark.dispatchTouchEvent(drag); mark.dispatchTouchEvent(move); mark.dispatchTouchEvent(up)
                    drag.recycle(); move.recycle(); up.recycle()
                    check(selected.isEmpty()) { "A swipe that started on the underline opened the word" }
                    check(params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE != 0) {
                        "The overlay kept accepting the swipe. This flag does not prove the reader scrolled."
                    }
                    val center = params.width / 2
                    val inkRows = (0 until params.height).filter { drawing.getPixel(center, it) != android.graphics.Color.TRANSPARENT }
                    val thicknessLimit = kotlin.math.ceil(density * 1.1f).toInt().coerceAtLeast(1)
                    check(inkRows.size in 1..thicknessLimit && params.y + inkRows.first() > row.bottom &&
                        params.y + inkRows.first() <= row.bottom + kotlin.math.ceil(density * 1.2f) + 1) {
                        "Ink must form a fine line directly below the local baseline"
                    }
                    check((inkRows.size until params.width - inkRows.size).all { x ->
                        drawing.getPixel(x, inkRows.first()) == palette.marker
                    }) {
                        "The underline must be continuous between its rounded ends"
                    }
                    drawing.recycle()
                    selected.clear()
                    mark.performClick()
                    check(selected == listOf(hit)) { "The underline should open the word note" }
                }
                annotations.show(page(listOf(first, adjacent)), listOf(hit), frame, screenArea = viewport)
                check(added.keys.none { it is TextView }) { "Dense text must not gain a paper chip" }
                selected.clear()
                added.keys.single().performClick()
                check(selected == listOf(hit)) { "A word underline must still open the note" }
                annotations.hide()
                check(added.keys.all { it.visibility == View.INVISIBLE })
            } finally {
                annotations.clear()
                frame.recycle()
            }
            check(added.isEmpty() && annotations.regions.isEmpty())
        }
    }

    private fun verifyFullPageTranslation() {
        verifyScrolledPageRequests()
        val prefs=targetContext.getSharedPreferences("lingfer_page_qa",android.content.Context.MODE_PRIVATE)
        var calls=0
        var allowed = true
        val translator=MultilingualTranslator(prefs,OfflineVocabulary(targetContext), aiAllowed = { allowed }) {system,user->
            calls++;check(system.contains("完整翻译每段"))
            val segments=org.json.JSONObject(user).getJSONArray("segments")
            val items=org.json.JSONArray()
            // Deliberately omit the second paragraph once, preserving the first.
            for(i in 0 until (if(calls==1) 1 else segments.length())) {
                val part=segments.getJSONObject(i)
                items.put(org.json.JSONObject().put("segmentId",part.getString("id")).put("translation","译："+part.getString("text")))
            }
            org.json.JSONObject().put("items",items).toString()
        }
        val lines=listOf("This is a book.","We maintain a habit.").mapIndexed {i,text->OcrLine("s$i",text,android.graphics.RectF(0f,0f,100f,20f),if(i==0) 0 else 16,emptyList())}
        val page=OcrPage(lines,1000,1600,"en")
        val options=ReadingOptions("auto","zh","cet6","advanced",true,"translation")
        var displayed=emptyList<PageParagraph>()
        try {
            var rejected=false
            try {translator.translatePage(page,options){displayed=it}} catch(_:IllegalStateException){rejected=true}
            check(rejected && displayed.first().translation!=null && displayed.last().translation==null) {"An omitted paragraph was accepted or previous result was lost"}
            allowed = false
            val blocked = runCatching { translator.translatePage(page, options) { displayed = it } }.exceptionOrNull()
            check(blocked is AiConsentRequired && calls == 1 && displayed.first().translation != null) {
                "Cached paragraphs must remain readable without sending the missing paragraph after revocation"
            }
            allowed = true
            val complete=translator.translatePage(page,options){displayed=it}
            check(complete.size==2 && complete.all{it.translation!=null}) {"Full translation incorrectly filtered basic words"}
            allowed = false
            translator.translatePage(page,options.copy(level="zhongkao")){}
            check(calls==2) {"Changing exam scope re-requested full translation"}
            check(ReadingOptions("auto","zh","cet4","intermediate",true,"translation").resolved("zh").target=="zh") {"Full translation changed the requested target language"}
            var sameLanguageRejected=false
            try {translator.translatePage(page,options.copy(target="en")){displayed=it}} catch(_:IllegalStateException){sameLanguageRejected=true}
            check(sameLanguageRejected && displayed.map{it.source}==lines.map{it.text} && calls==2) {"Same-language error lost original text or requested the service"}
        } finally {translator.close()}
    }
    private fun verifyScreenReadingDirections() {
        val chinese = "语言选项决定翻译结果，本段原文会保留在阅读面板中。"
        val english = "The original passage remains visible while the translation is being prepared."
        val sample = NativeOcrEngine.languageSample("Reading Mode\n$chinese\n$chinese")
        check(!sample.contains("Reading Mode"))
        check(NativeOcrEngine.detectedLanguage("und", sample) == "zh")
        check(NativeOcrEngine.detectedLanguage("und", "Menu 中文") == "und")
        check(NativeOcrEngine.detectedLanguage("zh", english) == "und")
        check(NativeOcrEngine.detectedLanguage("en-US", english) == "en")

        val prefs = targetContext.getSharedPreferences("lingfer_translation_direction_qa", android.content.Context.MODE_PRIVATE)
        val prompts = mutableListOf<String>()
        val translator = MultilingualTranslator(prefs, OfflineVocabulary(targetContext), { true }) { system, user ->
            prompts.add(system)
            val part = org.json.JSONObject(user).getJSONArray("segments").getJSONObject(0)
            val translation = if (system.contains("目标为英语")) english else chinese
            val item = org.json.JSONObject().put("segmentId", part.getString("id")).put("translation", translation)
            org.json.JSONObject().put("items", org.json.JSONArray().put(item)).toString()
        }
        val options = ReadingOptions("auto", "en", "cet4", "basic", true, "translation")
        val original = listOf(PageParagraph("p0", chinese))
        try {
            val chineseToEnglish = translator.translateParagraphs(original, "zh", options) {}
            check(chineseToEnglish.single().translation == english && prompts.last().contains("原文为中文，目标为英语"))
            val englishToChinese = translator.translateParagraphs(
                listOf(PageParagraph("p1", english)), "en", options.copy(target = "zh"),
            ) {}
            check(englishToChinese.single().translation == chinese && prompts.last().contains("原文为英语，目标为中文"))

            val explicit = translator.translateParagraphs(original, "en", options.copy(source = "zh")) {}
            check(explicit == chineseToEnglish && prompts.size == 2) { "Explicit Chinese did not take precedence over auto detection" }
            val uncertain = translator.translateParagraphs(original, "und", options) {}
            check(uncertain == chineseToEnglish && prompts.size == 3 &&
                prompts.last().contains("请根据每段内容识别原文语言，目标为英语"))

            val sameLanguage = runCatching { translator.translateParagraphs(original, "zh", options.copy(target = "zh")) {} }
            check(sameLanguage.exceptionOrNull()?.message?.contains("相同语言") == true && prompts.size == 3)

            val newIds = listOf(original.single().copy(id = "new"))
            val originalDirection = TranslationDirection("zh", "en")
            check(reusePageTranslations(newIds, chineseToEnglish, originalDirection, originalDirection).single().translation == english)
            check(reusePageTranslations(newIds, chineseToEnglish, originalDirection, TranslationDirection("zh", "fr")) == newIds)
            check(reusePageTranslations(newIds, chineseToEnglish, originalDirection, TranslationDirection("en", "en")) == newIds)
        } finally {
            translator.close()
        }
    }

    private fun verifyScrolledPageRequests() {
        val prefs = targetContext.getSharedPreferences("lingfer_scrolled_page_qa", android.content.Context.MODE_PRIVATE)
        val options = ReadingOptions("en", "zh", "cet4", "basic", true, "translation")
        val repeated = listOf(PageParagraph("s0", "A repeated footnote."), PageParagraph("s4", "A repeated footnote."))
        var current = true
        var requests = 0
        val delivered = mutableListOf<List<PageParagraph>>()
        val translator = MultilingualTranslator(prefs, OfflineVocabulary(targetContext), { true }) { _, user ->
            requests++
            val parts = org.json.JSONObject(user).getJSONArray("segments")
            check(parts.length() == 1) { "Repeated paragraphs should only be submitted once" }
            if (requests == 1) current = false  // the reader turned to the next page during the HTTP request
            val item = org.json.JSONObject().put("segmentId", parts.getJSONObject(0).getString("id")).put("translation", "同一条脚注。")
            org.json.JSONObject().put("items", org.json.JSONArray().put(item)).toString()
        }
        try {
            val interrupted = runCatching { translator.translateParagraphs(repeated, "en", options, { current }, delivered::add) }.exceptionOrNull()
            check(interrupted is java.util.concurrent.CancellationException && delivered.flatten().all { it.translation == null })
            current = true
            val translated = translator.translateParagraphs(repeated, "en", options, { current }, delivered::add)
            check(requests == 2 && translated.map { it.id } == listOf("s0", "s4") && translated.all { it.translation == "同一条脚注。" })
            translator.translateParagraphs(listOf(PageParagraph("new-page-id", repeated.first().source)), "en", options) {}
            check(requests == 2) { "Reflowing or revisiting the same paragraph must use the translation cache" }
        } finally { translator.close() }
    }

    private fun verifySelectedParagraph() {
        val box = android.graphics.RectF(20f, 30f, 360f, 55f)
        verifyWrappedArticleParagraphs()
        val texts = listOf("They maintain the road.", "They maintain an orchard.", "The trees are old.", "I like apples.")
        var offset = 0
        val lines = texts.mapIndexed { i, text ->
            val paragraphId = listOf("road", "orchard", "orchard", "apples")[i]
            OcrLine("s$i", text, box, offset, emptyList(), paragraphId).also { offset += text.length + 1 }
        }
        val page = OcrPage(lines, 390, 844)
        val start = lines[1].start + texts[1].indexOf("maintain")
        val hit = WordHit("maintain", "maintain", "维持", emptySet(), texts[1], sourceStart = start, sourceEnd = start + 8)
        val selected = checkNotNull(page.paragraphFor(hit))
        check(selected.source == texts[1] + " " + texts[2]) { "Word card selected the first occurrence, a single line, or a neighbouring paragraph" }
        check(page.paragraphFor(hit.copy(sourceStart = 0, sourceEnd = 8)) == null) { "A stale word offset selected unrelated text" }
        check(page.paragraphs.map { it.id } == listOf("road", "orchard", "apples"))

        val requests = mutableListOf<String>()
        val prefs = targetContext.getSharedPreferences("lingfer_paragraph_qa", android.content.Context.MODE_PRIVATE)
        val options = ReadingOptions("auto", "zh", "cet4", "intermediate", true, "learning")
        var allowed = true
        val translation = "他们照料着一座果园。那些树很老了。"
        val translator = MultilingualTranslator(prefs, OfflineVocabulary(targetContext), { allowed }) { _, user ->
            val input = org.json.JSONObject(user).getJSONArray("segments")
            val output = org.json.JSONArray()
            for (i in 0 until input.length()) {
                val item = input.getJSONObject(i)
                val text = item.getString("text")
                requests.add(text)
                output.put(org.json.JSONObject().put("segmentId", item.getString("id")).put("translation", if (text == selected.source) translation else "固定译文"))
            }
            org.json.JSONObject().put("items", output).toString()
        }
        try {
            val result = translator.translateParagraphs(listOf(selected), page.language, options) {}
            check(requests == listOf(selected.source) && result.single().translation == translation)
            allowed = false
            check(translator.translateParagraphs(listOf(selected), page.language, options) {} == result)
            check(runCatching { translator.translateParagraphs(listOf(page.paragraphs.last()), page.language, options) {} }.exceptionOrNull() is AiConsentRequired)
            check(requests.size == 1) { "A cached or unauthorised selection sent a request" }
            allowed = true
            val complete = translator.translatePage(page, options) {}
            check(complete.size == 3 && complete[1] == result.single() && requests == listOf(selected.source, texts.first(), texts.last())) {
                "Page translation re-requested the selected paragraph or lost paragraph boundaries"
            }
            requests.clear()
            val longParagraph = PageParagraph("long", "a".repeat(1399) + "🌷" + " grows here.")
            val longResult = translator.translateParagraphs(listOf(longParagraph), page.language, options) {}
            check(longResult.single().source == longParagraph.source && longResult.single().translation != null)
            check(requests.size == 2 && requests.joinToString("") == longParagraph.source)
            check(requests.none { Character.isLowSurrogate(it.first()) || Character.isHighSurrogate(it.last()) })
            verifyOnMain {
                var opened = false
                val card = NativeReadingPanel(targetContext, hit, "cet4", "学习范围", listOf("cet4" to "四级"), listOf(hit), "[]",
                    onSave = {}, onKnown = {}, onExplain = {}, onClose = {}, onRefresh = {}, onStop = {}, onScope = {}, onWord = {},
                    onParagraph = { opened = true })
                all(card).filterIsInstance<Button>().single { it.text == "翻译这段" }.performClick()
                check(opened)
                var closed = false
                val width = NativeReadingStyle.dp(targetContext, 360f)
                val limit = NativeReadingStyle.dp(targetContext, 520f)
                val paired = NativePageTranslationPanel(targetContext, { closed = true }, {}, {}, title = "段落对照", maxPanelHeight = limit)
                paired.show(result, false, null)
                val labels = all(paired).filterIsInstance<TextView>().map { it.text.toString() }
                check(labels.containsAll(listOf("段落对照", selected.source, translation)) && texts.first() !in labels && texts.last() !in labels)
                val widthSpec = View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY)
                val heightSpec = View.MeasureSpec.makeMeasureSpec(limit * 2, View.MeasureSpec.AT_MOST)
                paired.measure(widthSpec, heightSpec)
                val height = paired.measuredHeight
                check(height in 1 until limit) { "Short paragraphs should leave the article visible" }
                paired.layout(0, 0, width, height)
                val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                val folder = File(targetContext.filesDir, "native-ui-qa").apply { mkdirs() }
                paired.draw(android.graphics.Canvas(bitmap))
                File(folder, "paragraph-paired.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
                bitmap.recycle()
                val long = PageParagraph("long", selected.source.repeat(40))
                val longTarget = translation.repeat(40)
                val viewport = all(paired).filterIsInstance<ScrollView>().single()
                fun arrange() {
                    paired.measure(widthSpec, heightSpec)
                    paired.layout(0, 0, paired.measuredWidth, paired.measuredHeight)
                }
                fun rowAt(text: String): Int {
                    val row = all(paired).filterIsInstance<TextView>().single { it.text.toString() == text }
                    return (row.parent as View).top + row.top - viewport.scrollY
                }
                paired.show(listOf(long), true, null)
                arrange()
                check(paired.measuredHeight == limit) { "Long paragraphs should scroll within the available height" }
                check(rowAt("等待译文…") in 0 until viewport.height && rowAt("等待译文…") < rowAt(long.source))
                viewport.scrollTo(0, rowAt(long.source) + NativeReadingStyle.dp(targetContext, 32f))
                val readingOffset = rowAt(long.source)
                check(readingOffset < 0)
                paired.show(listOf(long.copy(translation = longTarget)), false, null)
                arrange()
                check(rowAt(long.source) == readingOffset) { "Receiving a translation moved the original line being read" }
                viewport.scrollTo(0, 0)
                check(rowAt(longTarget) in 0 until viewport.height && rowAt(long.source) > rowAt(longTarget)) {
                    "A long original filled the entire first viewport before its completed translation"
                }
                paired.show(listOf(PageParagraph("reverse", translation.repeat(40), selected.source)), false, null)
                arrange()
                check(rowAt(selected.source) in 0 until viewport.height && rowAt(selected.source) < rowAt(translation.repeat(40)))
                all(paired).filterIsInstance<Button>().single { it.text == "关闭面板" }.performClick()
                check(closed)
            }
        } finally { translator.close() }
    }

    private fun verifyWrappedArticleParagraphs() {
        // Geometry from the public ReadingFixtureActivity on the 1080px AVD.
        // The OCR originally returned its first body paragraph as three buttons.
        val rows = listOf(
            "A clearer view" to android.graphics.RectF(80f, 226f, 725f, 304f),
            "Researchers maintain that" to android.graphics.RectF(83f, 405f, 840f, 457f),
            "consistent practice is more" to android.graphics.RectF(83f, 523f, 849f, 588f),
            "effective than occasional effort." to android.graphics.RectF(82f, 638f, 990f, 696f),
            "A familiar context can reveal a" to android.graphics.RectF(80f, 770f, 965f, 828f),
            "subtle distinction and make an" to android.graphics.RectF(80f, 891f, 965f, 943f),
            "unfamiliar expression easier to" to android.graphics.RectF(82f, 1006f, 977f, 1074f),
            "remember." to android.graphics.RectF(82f, 1129f, 380f, 1183f),
            "Other column" to android.graphics.RectF(720f, 400f, 972f, 450f),
            "NEXT TITLE" to android.graphics.RectF(995f, 400f, 1079f, 450f),
        )
        val first = "Researchers maintain that consistent practice is more effective than occasional effort."
        val second = "A familiar context can reveal a subtle distinction and make an unfamiliar expression easier to remember."
        for (oneBlock in listOf(false, true)) {
            var offset = 0
            val raw = rows.mapIndexed { i, (text, bounds) ->
                OcrLine("s$i", text, bounds, offset, emptyList(), if (oneBlock) "all" else "b$i").also { offset += text.length + 1 }
            }
            val page = OcrPage(OcrPage.indexParagraphs(raw), 1080, 2400)
            check(page.paragraphs.map { it.source } == listOf(rows.first().first, first, second, "Other column", "NEXT TITLE")) {
                "Visual line wrapping changed the public article's paragraphs: ${page.paragraphs}"
            }
            val start = page.text.indexOf("maintain")
            val hit = WordHit("maintain", "maintain", "保持", emptySet(), rows[1].first, sourceStart = start, sourceEnd = start + 8)
            check(page.paragraphFor(hit)?.source == first)
        }
    }

    private fun verifyAiConsent() {
        val prefs = targetContext.getSharedPreferences("lingfer_transport_consent_qa", android.content.Context.MODE_PRIVATE)
        prefs.edit().clear().apply()
        var calls = 0
        val translator = MultilingualTranslator(prefs, OfflineVocabulary(targetContext), { NativeAiConsent.isAllowed(prefs) }) { _, _ ->
            calls++
            "已授权的语境讲解"
        }
        val options = ReadingOptions("auto", "zh", "cet4", "intermediate", true, "learning")
        val line = OcrLine("s0", "We maintain a healthy habit.", android.graphics.RectF(0f, 0f, 300f, 50f), 0, emptyList())
        val page = OcrPage(listOf(line), 300, 500, "en")
        fun assertDenied(operation: () -> Unit) {
            val before = calls
            check(runCatching(operation).exceptionOrNull() is AiConsentRequired && calls == before) {
                "A request proceeded without current consent"
            }
        }
        try {
            val hit = translator.analyze(page, options, emptySet()).first { it.word == "maintain" }
            check(hit.translation.isNotBlank() && hit.context.contains("maintain") && calls == 0)
            assertDenied { translator.explain(hit, options) }
            assertDenied { translator.analyze(page.copy(language = "fr"), options, emptySet()) }
            var original = ""
            assertDenied { translator.translatePage(page, options.copy(mode = "translation")) { original = it.single().source } }
            check(original == line.text)

            prefs.edit().putLong(NativeAiConsent.versionKey, 0).putBoolean(NativeAiConsent.allowedKey, true).apply()
            assertDenied { translator.explain(hit, options) }
            prefs.edit().putString(NativeAiConsent.versionKey, "1").apply()
            assertDenied { translator.explain(hit, options) }
            prefs.edit().putLong(NativeAiConsent.versionKey, 1).apply()
            check(translator.explain(hit, options) == "已授权的语境讲解" && calls == 1)
            prefs.edit().putBoolean(NativeAiConsent.allowedKey, false).apply()
            assertDenied { translator.explain(hit, options) }
            assertDenied { translator.translatePage(page, options.copy(mode = "translation")) {} }
        } finally {
            translator.close()
            prefs.edit().clear().apply()
        }
    }

    private fun verifyResumeSnapshot() {
        val prefs = targetContext.getSharedPreferences("lingfer_projection_interruption_qa", android.content.Context.MODE_PRIVATE)
        val original = "The stored page can be opened after an interruption."
        val translations = "[{\"id\":\"p0\",\"source\":\"$original\",\"translation\":\"已保留的译文\"}]"
        try {
            prefs.edit().clear().apply()
            ScreenReaderState.setResumePending(prefs, true)
            check(!ScreenReaderState.hasResumeSnapshot(prefs))
            prefs.edit().putString("lastText", original).putString("lastTranslationSegments", translations).apply()
            ScreenReaderState.setResumePending(prefs, true)
            check(ScreenReaderState.hasResumeSnapshot(prefs))
            ScreenReaderState.setResumePending(prefs, false)
            check(!ScreenReaderState.hasResumeSnapshot(prefs))
            check(prefs.getString("lastText", null) == original)
            check(prefs.getString("lastTranslationSegments", null) == translations)
        } finally {
            prefs.edit().clear().apply()
        }
    }

    private fun verifyMenuNavigation() {
        verifyOnMain {
            val prefs = targetContext.getSharedPreferences("lingfer_menu_navigation_qa", android.content.Context.MODE_PRIVATE)
            prefs.edit().clear().apply()
            try {
                val defaults = ReadingOptions.load(prefs)
                check(defaults.source == "auto" && defaults.target == "zh" && defaults.mode == "translation")
                prefs.edit().putString("level", "cet6").putBoolean("automatic", false)
                    .putString("readingMode", "learning").apply()

                var paused = false
                var stopped = false
                var refreshed = false
                var openedPages = 0
                var chosen: PageParagraph? = null
                val changes = mutableListOf<ReadingOptions>()
                val paragraph = PageParagraph("first", "An easy paragraph with no selected words.")
                fun makeMenu(openTargetLanguage: Boolean = false) = NativeReadingMenu(
                    targetContext, ReadingOptions.load(prefs), false, emptyList(),
                    onClose = {}, onPause = { paused = true }, onRefresh = { refreshed = true }, onStop = { stopped = true },
                    onPreferences = { options -> options.saveMenuChanges(prefs); changes += options },
                    onWord = {}, onPage = { openedPages++ },
                    paragraphs = listOf(paragraph), onParagraph = { chosen = it },
                    detectedLanguage = "fr", openTargetLanguage = openTargetLanguage,
                )
                val menu = makeMenu()
                fun buttons(view: View = menu) = all(view).filterIsInstance<Button>().filter { it.visibility == View.VISIBLE }
                fun labels(view: View = menu) = buttons(view).map { it.text.toString() }
                fun tap(label: String, view: View = menu) {
                    val button = buttons(view).single { it.text.toString() == label }
                    check(button.performClick())
                }

                check(labels().drop(1).take(2) == listOf("翻译语言 · 自动识别 → 中文", "阅读方式 · 学习辅助"))
                check(labels().none { it in setOf("更多", "阅读设置", "对照阅读") || it.startsWith("回到") })
                check(labels().count { it == "重新识别当前页" } == 1)
                tap("查看本页对照")
                tap("选段翻译")
                tap(paragraph.source)
                check(openedPages == 1 && chosen == paragraph && changes.isEmpty())
                tap("返回")
                tap("本页词卡")
                check(labels().none { it.contains("重新识别") })
                tap("返回")
                tap("重新识别当前页")
                tap("暂停识别")
                check(refreshed && paused)

                tap("阅读方式 · 学习辅助")
                check(buttons().single { it.text == "学习辅助" }.isSelected)
                tap("对照阅读")
                check("阅读方式 · 对照阅读" in labels() && ReadingOptions.load(prefs).mode == "translation")
                check(openedPages == 2) { "Selecting comparison saved the mode but never opened the translation" }
                check("选段翻译" !in labels() && "本页词卡" !in labels())
                val persistedChanges = changes.size
                tap("阅读方式 · 对照阅读")
                tap("对照阅读")
                check(openedPages == 3 && changes.size == persistedChanges) { "Tapping the selected mode must still show the page" }
                tap("阅读方式 · 对照阅读")
                tap("学习辅助")

                tap("翻译语言 · 自动识别 → 中文")
                tap("译文 · 中文")
                check(buttons().single { it.text == "中文" }.isSelected)
                check("自动识别" !in labels())
                tap("法语")
                check("翻译语言 · 自动识别 → 法语" in labels() && ReadingOptions.load(prefs).target == "fr")
                tap("翻译语言 · 自动识别 → 法语")
                tap("原文 · 自动识别")
                val beforeCollision = changes.size
                tap("法语")
                check(changes.size == beforeCollision + 1)
                check("翻译语言 · 法语 → 中文" in labels())
                val collision = ReadingOptions.load(prefs)
                check(collision.source == "fr" && collision.target == "zh" && !collision.automatic)
                tap("翻译语言 · 法语 → 中文")
                tap("原文 · 法语")
                tap("自动识别")
                tap("阅读方式 · 学习辅助")
                tap("参考难度 · 进阶")
                check(buttons().single { it.text == "进阶" }.isSelected)
                check("六级" !in labels())
                tap("高阶")
                val saved = ReadingOptions.load(prefs)
                check(saved.learningScope("fr").value == "advanced" && saved.learningScope("en").value == "cet6") {
                    "Changing French reading difficulty must preserve the English exam range"
                }
                val reopened = makeMenu()
                check("翻译语言 · 自动识别 → 中文" in labels(reopened))
                tap("阅读方式 · 学习辅助", reopened)
                check("参考难度 · 高阶" in labels(reopened))
                tap("停止阅读")
                check(stopped)

                var targetPicker: NativeReadingMenu? = null
                var requestedFresh = 0
                var openedApp = false
                var dismissed = false
                val panel = NativePageTranslationPanel(
                    targetContext, onClose = { dismissed = true }, onRetry = { requestedFresh++ }, onStop = {},
                    onChooseTargetLanguage = { targetPicker = makeMenu(openTargetLanguage = true) },
                    snapshotLabel = "打开时的原文", onReadCurrentScreen = { requestedFresh++ }, onOpenReaderApp = { openedApp = true },
                )
                fun panelText() = all(panel).filterIsInstance<TextView>().map { it.text.toString() }
                panel.show(listOf(paragraph), true, null)
                check("正在翻译 0 / 1 段" in panelText() && paragraph.source in panelText())
                panel.show(listOf(paragraph.copy(translation = "一段无需标词的正文。")), false, null)
                check("已翻译 1 / 1 段" in panelText() && "一段无需标词的正文。" in panelText())
                tap("读取当前屏", panel)
                panel.show(emptyList(), false, null)
                check(panelText().none { "0 / 0" in it } && panelText().any { "没有识别到" in it })
                tap("重新识别当前屏", panel)
                tap("关闭面板", panel)
                check(requestedFresh == 2 && dismissed)
                panel.show(listOf(paragraph), false, NativeAiConsent.prompt)
                tap("打开语渡", panel)
                check(openedApp)

                panel.show(listOf(paragraph), false, "原文和译文设为了相同语言。")
                tap("切换译文语言", panel)
                val picker = checkNotNull(targetPicker)
                check(all(picker).filterIsInstance<TextView>().any { it.text == "译文语言" })
                check("自动识别" !in labels(picker) && "翻译语言 · 自动识别 → 中文" !in labels(picker))
                tap("英语", picker)
                check("翻译语言 · 自动识别 → 英语" in labels(picker) && ReadingOptions.load(prefs).target == "en")
                check(openedPages == 4) { "The same-language recovery must return directly to comparison" }
            } finally {
                prefs.edit().clear().apply()
            }
        }
    }

    private fun verifyTranslationReuse() {
        val prefs=targetContext.getSharedPreferences("lingfer_cache_regression",android.content.Context.MODE_PRIVATE)
        val vocabulary=OfflineVocabulary(targetContext)
        var calls=0
        val translator=MultilingualTranslator(prefs,vocabulary, aiAllowed = { true }) { _,user ->
            calls++
            val segments=org.json.JSONObject(user).getJSONArray("segments")
            val items=org.json.JSONArray()
            for(i in 0 until segments.length()) {
                val segment=segments.getJSONObject(i)
                if(segment.getString("text").contains("坚持")) items.put(org.json.JSONObject().put("segmentId",segment.getString("id")).put("source","坚持").put("word","maintain").put("translation","maintain"))
            }
            org.json.JSONObject().put("items",items).toString()
        }
        fun page(menu:Boolean):OcrPage {
            val texts=if(menu) listOf("目录","他们坚持每天练习并保持这个良好习惯。") else listOf("他们坚持每天练习并保持这个良好习惯。")
            var offset=0
            val lines=texts.mapIndexed {i,text->
                val box=android.graphics.RectF(30f,100f+i*80,900f,150f+i*80)
                val start=offset;offset+=text.length+1
                OcrLine("s$i",text,box,start,text.mapIndexed {j,ch->OcrWord(ch.toString(),android.graphics.RectF(30f+j*24,box.top,54f+j*24,box.bottom),start+j,start+j+1)})
            }
            return OcrPage(lines,1000,1600,"zh")
        }
        try {
            val options=ReadingOptions("auto","zh","cet4","intermediate",true,"learning")
            val original=translator.analyze(page(false),options,emptySet())
            check(original.single().word=="maintain" && original.single().targetLanguage=="en") {"Chinese reading did not retain its English exam scope"}
            val menu=page(true)
            val moved=translator.analyze(menu,options,emptySet())
            check(calls==1) {"Temporary menu re-requested unchanged reading text"}
            check(menu.text.substring(moved.single().sourceStart!!,moved.single().sourceEnd!!)=="坚持") {"Cached word wasn't remapped to the current page"}
            check(translator.analyze(menu,options,setOf("maintain")).isEmpty()) {"Known word was not excluded"}
            check(translator.analyze(menu,options,emptySet()).size==1 && calls==1) {"Undoing known-word exclusion lost cached vocabulary"}
        } finally {translator.close()}
    }
    private fun runCase(index:Int,width:Int,height:Int,scale:Float) {
        val config=Configuration(targetContext.resources.configuration).apply {screenWidthDp=width;screenHeightDp=height;fontScale=scale}
        val context=targetContext.createConfigurationContext(config)
        val windows=targetContext.getSystemService(android.content.Context.WINDOW_SERVICE) as WindowManager
        val fixture=WordHit("maintain","maintain","vt. 维持；坚持；主张",setOf("cet4"),"Researchers maintain that consistent practice is more effective than occasional effort.")
        val choices=listOf("zhongkao" to "中考","gaokao" to "高考","cet4" to "四级","cet6" to "六级","kaoyan" to "考研","ielts" to "雅思","toefl" to "托福")
        lateinit var panel:NativeReadingPanel
        var requests=0;var saves=0;var chosen="";var closed=false;var stopped=false
        fun remove(){if(panel.isAttachedToWindow) windows.removeViewImmediate(panel)}
        verifyOnMain {
            panel=NativeReadingPanel(context,fixture,"cet4","学习范围",choices,listOf(fixture),"[]",
                onSave={saves++},onKnown={},onExplain={requests++;panel.showLoading()},
                onClose={closed=true;remove()},onRefresh={},onStop={stopped=true;remove()},
                onScope={chosen=it},onWord={})
            val panelWidth=if(width>=680) minOf(440,(width*.48f).toInt()-12) else minOf(440,width-24)
            val params=GlassAnnotations.overlayParams(NativeReadingStyle.dp(context,panelWidth.toFloat()),NativeReadingStyle.dp(context,height*.72f)).apply {gravity=Gravity.CENTER}
            windows.addView(panel,params);panel.showLoading()
        }
        try {
            waitForIdleSync();capture("case-$index-loading")
            var views=all(panel)
            check(views.filterIsInstance<TextView>().any{it.text.toString()==fixture.context}) {"Original sentence cleared while loading"}
            check(views.filterIsInstance<TextView>().any{it.text.toString()==fixture.translation}) {"Offline meaning cleared while loading"}
            check(views.filterIsInstance<Button>().first{it.text.toString()=="正在讲解"}.isEnabled.not()) {"Loading retry was not disabled"}
            verifyOnMain { panel.showOffline(null) }
            check(views.filterIsInstance<TextView>().any { it.text.toString() == NativeAiConsent.prompt })
            check(views.filterIsInstance<TextView>().any { it.text.toString() == fixture.translation })
            check(views.filterIsInstance<TextView>().any { it.text.toString() == fixture.context })
            check(views.filterIsInstance<Button>().none { it.text.contains("讲解") && it.visibility == View.VISIBLE })
            verifyOnMain {panel.showAnswer("详解暂未响应，原词译义和收藏仍可使用。")}
            verifyOnMain {
                val message=all(panel).filterIsInstance<TextView>().first{it.text.toString()=="详解暂未响应，原词译义和收藏仍可使用。"}
                message.requestRectangleOnScreen(Rect(0,0,message.width,minOf(message.height,all(panel).filterIsInstance<ScrollView>().first().height)),true)
            }
            waitForIdleSync();capture("case-$index-error")
            views=all(panel)
            check(views.filterIsInstance<TextView>().any{it.text.toString()==fixture.context}) {"Original sentence cleared on error"}
            check(views.filterIsInstance<TextView>().any{it.text.toString()==fixture.translation}) {"Offline meaning cleared on error"}
            val retry=views.filterIsInstance<Button>().first{it.text.toString()=="重新请求讲解"}
            check(retry.isEnabled)
            verifyOnMain {retry.performClick()}
            check(requests==1) {"Retry did not call the supplied callback"}
            verifyOnMain {panel.showAnswer("本句 maintain 表示坚持认为或主张，后接 that 从句。");all(panel).filterIsInstance<ImageButton>().first().performClick()}
            check(saves==1)
            check(all(panel).filterIsInstance<ImageButton>().first().contentDescription.toString().startsWith("已收藏"))
            capture("case-$index-retry-saved")
            val scope=all(panel).filterIsInstance<Button>().first{it.text.toString().contains("四级")}
            verifyOnMain {scope.performClick()}
            val scopeViews=all(panel).filterIsInstance<Button>()
            check(choices.all{(_,name)->scopeViews.any{it.text.toString().startsWith(name)}}) {"Scope list missing an exam range"}
            verifyOnMain {scopeViews.first{it.text.toString()=="六级"}.performClick()}
            check(chosen=="cet6")
            verifyOnMain {all(panel).filterIsInstance<Button>().first{it.text.toString()==if(index==1) "停止阅读" else "关闭"}.performClick()}
            check(if(index==1) stopped else closed)
            check(panel.parent==null)
        } finally {verifyOnMain {remove()}}
    }
    private fun all(view:View):List<View> = listOf(view)+if(view is ViewGroup) (0 until view.childCount).flatMap{all(view.getChildAt(it))} else emptyList()
    private fun capture(name:String) {
        Thread.sleep(250)
        val image=uiAutomation.takeScreenshot() ?: error("No screenshot available")
        val folder=File(targetContext.filesDir,"native-ui-qa").apply {mkdirs()}
        File(folder,"$name.png").outputStream().use{image.compress(Bitmap.CompressFormat.PNG,100,it)}
        image.recycle()
    }
}
