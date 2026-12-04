package com.wang.lingfer.screen

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import com.google.mlkit.nl.languageid.LanguageIdentification
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

class NativeOcrEngine {
    private val recognizers = mutableMapOf<String, TextRecognizer>()
    private val identifier = LanguageIdentification.getClient()
    @Volatile private var closed = false
    @Synchronized private fun recognizer(language: String) = recognizers.getOrPut(language) {
        when (language) {
            "zh", "auto", "chinese" -> TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
            "ja", "japanese" -> TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())
            "ko", "korean" -> TextRecognition.getClient(KoreanTextRecognizerOptions.Builder().build())
            "hi", "devanagari" -> TextRecognition.getClient(DevanagariTextRecognizerOptions.Builder().build())
            else -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        }
    }

    fun recognize(bitmap: Bitmap, source: String, excluded: List<RectF> = emptyList(), screenChrome: Boolean = false, callback: (OcrPage?, Exception?) -> Unit) {
        recognize(InputImage.fromBitmap(bitmap, 0), bitmap.width, bitmap.height, source, excluded, screenChrome, callback)
    }

    fun recognize(image: InputImage, width: Int, height: Int, source: String, excluded: List<RectF> = emptyList(), screenChrome: Boolean = false, callback: (OcrPage?, Exception?) -> Unit) {
        if (closed) return
        recognizer(source).process(image).addOnSuccessListener { text ->
            if (closed) return@addOnSuccessListener
            val page = OcrPage.from(text, width, height, excluded, screenChrome)
            if (source != "auto" && source in ReadingOptions.languages) {
                callback(page.copy(language = source), null)
                return@addOnSuccessListener
            }
            val prose = if (screenChrome) page.readingParagraphs.joinToString("\n") { it.source } else page.text
            val sample = languageSample(prose.ifBlank { page.text }).take(3000)
            if (sample.isBlank()) {
                callback(page.copy(language = "und"), null)
                return@addOnSuccessListener
            }
            identifier.identifyLanguage(sample).addOnCompleteListener { task ->
                if (!closed) {
                    val detected = if (task.isSuccessful) task.result else null
                    callback(page.copy(language = detectedLanguage(detected, sample)), null)
                }
            }
        }.addOnFailureListener { if (!closed) callback(null, it) }
    }
    companion object {
        // Mask pixels before ML Kit groups them into words or identifies a script.
        // Post-recognition box tests alone cannot split mixed document/overlay words.
        // The fill follows nearby paper and extends past the window, so a hard white
        // edge or a leftover stroke is not read as a short fragment.
        internal fun maskOverlayPixels(frame: Bitmap, excluded: List<RectF>, expandPx: Float = 10f): Bitmap {
            if (excluded.isEmpty() || frame.width <= 0 || frame.height <= 0) return frame
            val result = if (frame.isMutable && frame.config != Bitmap.Config.HARDWARE) frame
                else frame.copy(Bitmap.Config.ARGB_8888, true)
            val canvas = Canvas(result)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val bounds = RectF(0f, 0f, result.width.toFloat(), result.height.toFloat())
            for (box in excluded) {
                val cover = RectF(box).apply { inset(-expandPx, -expandPx) }
                if (!cover.intersect(bounds)) continue
                paint.color = samplePaper(result, cover)
                canvas.drawRect(cover, paint)
            }
            return result
        }

        private fun samplePaper(bitmap: Bitmap, cover: RectF): Int {
            val samples = ArrayList<Int>(8)
            val xs = floatArrayOf(cover.left - 2f, cover.centerX(), cover.right + 2f)
            val ys = floatArrayOf(cover.top - 2f, cover.centerY(), cover.bottom + 2f)
            for (y in ys) for (x in xs) {
                if (cover.contains(x, y)) continue
                val px = x.toInt()
                val py = y.toInt()
                if (px < 0 || py < 0 || px >= bitmap.width || py >= bitmap.height) continue
                samples.add(bitmap.getPixel(px, py))
            }
            return OcrNoise.paperColor(samples)
        }


        private val latin = Regex("[\\p{IsLatin}]")
        private val han = Regex("[\\p{IsHan}]")
        private val kanaOrHangul = Regex("[\\p{IsHiragana}\\p{IsKatakana}\\p{IsHangul}]")

        // Give article prose priority over short labels that surround it.
        internal fun languageSample(text: String): String {
            val prose = text.lineSequence().filter { it.count(Char::isLetter) >= 18 }.joinToString("\n")
            val sample = if (prose.count(Char::isLetter) >= 36) prose else text
            val letters = sample.count(Char::isLetter)
            val latinLetters = latin.findAll(sample).count()
            return if (latinLetters >= 60 && latinLetters >= (letters - latinLetters) * 3) {
                sample.map { ch ->
                    if (ch.isLetter() && Character.UnicodeScript.of(ch.code) != Character.UnicodeScript.LATIN) ' ' else ch
                }.joinToString("")
            } else sample
        }

        internal fun detectedLanguage(modelTag: String?, sample: String): String {
            val code = modelTag?.substringBefore('-')
            val hanLetters = han.findAll(sample).count()
            if (code == "zh" && hanLetters == 0 && modelTag != "zh-Latn") return "und"
            if (!code.isNullOrBlank() && code != "und") return code

            // Han alone in a label is not proof of a Chinese page. Keep other
            // undetermined languages unknown rather than guessing English.
            val letters = sample.count(Char::isLetter)
            return if (hanLetters >= 12 && hanLetters * 4 >= letters * 3 && !kanaOrHangul.containsMatchIn(sample)) {
                "zh"
            } else "und"
        }
    }
    @Synchronized fun close() { closed = true; recognizers.values.forEach { it.close() }; identifier.close() }
}
