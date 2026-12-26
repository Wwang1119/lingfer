package com.wang.lingfer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.File
import android.os.Environment
import android.os.Process

internal object IncomingFileInbox {
    fun extractUri(intent: Intent?): Uri? {
        if (intent == null) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                val streamUri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
                }
                streamUri ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
            }
            else -> null
        }
    }

    fun stageAndValidate(context: Context, uri: Uri, mimeHint: String?): Map<String, Any?> {
        val failed = mapOf("error" to "read_failed")
        return try {
            val input = when (uri.scheme) {
                "content" -> {
                    val authority = uri.authority ?: return failed
                    val provider = context.packageManager.resolveContentProvider(authority, 0)
                    if (provider?.applicationInfo?.uid == Process.myUid()) return failed
                    context.contentResolver.openInputStream(uri)
                }
                // Older file managers may send a file URL. Keep this to ordinary
                // shared storage and never interpret an app-private path as an import.
                "file" -> {
                    if (!uri.authority.isNullOrEmpty()) return failed
                    val source = File(uri.path ?: return failed)
                    @Suppress("DEPRECATION")
                    val publicRoot = Environment.getExternalStorageDirectory()
                    val approved = IncomingDocument.sharedFile(source, publicRoot) ?: return failed
                    approved.inputStream()
                }
                else -> return failed
            } ?: return failed
            input.use {
                IncomingDocument.stage(it, resolveDisplayName(context, uri), mimeHint, context.cacheDir)
            }
        } catch (_: Exception) {
            failed
        }
    }

    private fun resolveDisplayName(context: Context, uri: Uri): String {
        if (uri.scheme == "content") {
            try {
                context.contentResolver.query(
                    uri,
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && cursor.moveToFirst()) {
                        val name = cursor.getString(idx)
                        if (!name.isNullOrBlank()) return name
                    }
                }
            } catch (_: Exception) {
                // Fallback to URI path segment below.
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/') ?: "document"
    }

}
