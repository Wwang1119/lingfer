package com.wang.lingfer.screen

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.EventChannel

object ScreenReaderState {
    private const val RESUME_PENDING = "resumeAfterProjectionStop"
    @Volatile var running = false
    @Volatile var paused = false
    @Volatile var hostActive = true
    var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    fun emit(value: Map<String, Any?>, isCurrent: () -> Boolean = { true }) {
        main.post { if (isCurrent()) sink?.success(value) }
    }

    internal fun setResumePending(prefs: SharedPreferences, pending: Boolean) {
        val edit = prefs.edit()
        if (pending && !prefs.getString("lastText", null).isNullOrBlank()) edit.putBoolean(RESUME_PENDING, true)
        else edit.remove(RESUME_PENDING)
        edit.apply()
    }

    internal fun hasResumeSnapshot(prefs: SharedPreferences): Boolean =
        prefs.getBoolean(RESUME_PENDING, false) && !prefs.getString("lastText", null).isNullOrBlank()

    fun status(context: Context): Map<String, Any?> {
        val prefs = context.getSharedPreferences("lingfer_screen", Context.MODE_PRIVATE)
        val options = ReadingOptions.load(prefs)
        val resumePending = !running && hasResumeSnapshot(prefs)
        val readingPreferences = mapOf(
            "sourceLanguage" to options.source,
            "targetLanguage" to options.target,
            "readingMode" to options.mode,
            "generalDifficulty" to options.difficulty,
            "automatic" to options.automatic,
        )
        return mutableMapOf<String,Any?>(
            "supported" to true,
            "running" to running,
            "paused" to paused,
            "resumePending" to resumePending,
            "level" to prefs.getString("level", "cet4"),
            "persistedReadingPreferences" to readingPreferences.filterKeys(prefs::contains),
            "overlayAllowed" to Settings.canDrawOverlays(context),
            "known" to (prefs.getStringSet("known", emptySet()) ?: emptySet()).toList(),
            "saved" to prefs.getString("saved", "[]"),
            "lastText" to prefs.getString("lastText", ""),
            "lastHits" to prefs.getString("lastHits", "[]"),
            "lastOptionsSignature" to prefs.getString("lastOptionsSignature", ""),
            "detectedLanguage" to prefs.getString("lastDetectedLanguage", "en")
        ).apply {
            putAll(readingPreferences)
            val sourcePreference = prefs.getString("lastTranslationRequestSource", null)
            val translatedSource = prefs.getString("lastTranslationSource", null)
            val translatedTarget = prefs.getString("lastTranslationTarget", null)
            val matchingDirection = options.mode == "translation" && translatedTarget == options.target &&
                (sourcePreference == options.source ||
                    (sourcePreference == null && (options.source == "auto" || options.source == translatedSource)))
            if ((matchingDirection || resumePending) &&
                prefs.getString("lastTranslatedText",null)==prefs.getString("lastText","")) {
                try {
                    val array=org.json.JSONArray(prefs.getString("lastTranslationSegments","[]"))
                    val parts=(0 until array.length()).map {i->val p=array.getJSONObject(i);mapOf("id" to p.optString("id"),"source" to p.optString("source"),"translation" to (p.opt("translation") as? String))}
                    if (parts.isNotEmpty()) {
                        put(if (matchingDirection) "translationSegments" else "resumeTranslationSegments", parts)
                        if (matchingDirection) {
                            put("translationRequestSource", sourcePreference)
                            put("translationSourceLanguage", translatedSource)
                            put("translationTargetLanguage", translatedTarget)
                            if (parts.any { it["translation"] == null }) {
                                val allowed = NativeAiConsent.isAllowed(NativeAiConsent.preferences(context))
                                val savedError = prefs.getString("lastTranslationError", null)
                                val error = when {
                                    savedError != null && savedError != NativeAiConsent.prompt -> savedError
                                    !allowed -> NativeAiConsent.prompt
                                    else -> "尚有段落未完成，请重试。"
                                }
                                put("translationError", error)
                            }
                        }
                    }
                } catch(_:Exception){}
            }
        }
    }
}
