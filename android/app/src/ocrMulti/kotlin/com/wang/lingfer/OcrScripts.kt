package com.wang.lingfer

import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

/** All models ship with this APK. Do not require a first-run download. */
internal object OcrScripts {
    fun create(language: String): TextRecognizer? = when (language) {
        "zh" -> TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
        "ja" -> TextRecognition.getClient(JapaneseTextRecognizerOptions.Builder().build())
        "en", "eu", "latin", "auto" -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        else -> null
    }
}
