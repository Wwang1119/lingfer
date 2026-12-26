package com.wang.lingfer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.webkit.MimeTypeMap
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.concurrent.Executor

/** A single user-selected SAF export, separate from file/image import callbacks. */
internal class LegacyExport(
    private val activity: Activity,
    private val executor: Executor,
    messenger: BinaryMessenger,
) {
    private class Request(val original: LegacyOriginal, val reply: MethodChannel.Result)
    private val channel = MethodChannel(messenger, "lingfer/legacy_export")
    private var pending: Request? = null
    private var writing = false

    init {
        channel.setMethodCallHandler { call, reply ->
            when {
                call.method != "saveCopy" -> reply.notImplemented()
                pending != null -> reply.error("busy", "正在保存另一份文件", null)
                else -> {
                    try {
                        val source = LegacyOriginal(
                            call.argument<String>("folder").orEmpty(),
                            call.argument<String>("leaf").orEmpty(),
                            call.argument<Number>("size")?.toLong() ?: 0,
                            call.argument<Number>("modified")?.toLong() ?: -1,
                        )
                        checkSource(source)
                        val request = Request(source, reply)
                        pending = request
                        launch(source)
                    } catch (_: Exception) {
                        pending = null
                        reply.error("unavailable", "无法打开原文件或保存位置", null)
                    }
                }
            }
        }
    }

    private fun checkSource(source: LegacyOriginal) = source.checked(
        activity.filesDir, activity.getDir("flutter", Context.MODE_PRIVATE),
    )

    @Suppress("DEPRECATION")
    private fun launch(source: LegacyOriginal) {
        val ext = source.leaf.substringAfterLast('.').lowercase(Locale.ROOT)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, source.leaf)
        }
        activity.startActivityForResult(intent, REQUEST)
    }

    fun handle(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != REQUEST) return false
        val request = pending ?: return true
        if (writing) return true
        val uri = data?.data
        if (resultCode == Activity.RESULT_CANCELED) {
            finish(request, false)
        } else if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            finish(request, null)
        } else {
            writing = true
            try {
                executor.execute {
                    val ok = try {
                        val original = request.original
                        checkSource(original).inputStream().use { input ->
                            checkNotNull(activity.contentResolver.openOutputStream(uri, "w")).use { output ->
                                original.copy(input, output)
                            }
                        }
                        checkSource(original)
                        true
                    } catch (_: Exception) {
                        null
                    }
                    activity.runOnUiThread { finish(request, ok) }
                }
            } catch (_: Exception) {
                finish(request, null)
            }
        }
        return true
    }

    private fun finish(request: Request, saved: Boolean?) {
        if (pending !== request) return
        pending = null
        writing = false
        if (saved == null) request.reply.error("copy_failed", "未能完整保存副本", null)
        else request.reply.success(saved)
    }

    fun detach() {
        channel.setMethodCallHandler(null)
        pending?.let { finish(it, null) }
    }

    private companion object { const val REQUEST = 0x4c52 }
}
