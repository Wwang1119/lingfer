package com.wang.lingfer

import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.TextRecognizer
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

/** Small APK. Never silently substitute a Latin model for Chinese or Japanese. */
internal object OcrScripts {
    fun create(language: String): TextRecognizer? = when (language) {
        "en", "eu", "latin", "auto" -> TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        else -> null
    }
}
