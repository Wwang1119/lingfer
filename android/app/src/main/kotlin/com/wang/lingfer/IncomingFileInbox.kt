package com.wang.lingfer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.zip.ZipFile

internal object IncomingFileInbox {
    private const val MAX_BYTES = 150L * 1024L * 1024L
    private val unsafeChars = Regex("""[\\/:*?"<>|\p{Cntrl}\p{Cf}]""")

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

    /**
     * Copies [uri] while holding temporary ContentProvider grant and validates
     * file magic bytes (`%PDF`, EPUB ZIP `mimetype`/`container.xml`, or plain text).
     */
    fun stageAndValidate(context: Context, uri: Uri, mimeHint: String?): Map<String, Any?> {
        val rawName = resolveDisplayName(context, uri)
        val cleanName = rawName.replace(unsafeChars, "_").trim().ifEmpty { "imported_document" }
        val inboxDir = File(context.cacheDir, "incoming_imports").apply { mkdirs() }
        val tempFile = File(inboxDir, "${UUID.randomUUID()}_$cleanName")

        try {
            val input = context.contentResolver.openInputStream(uri)
                ?: return mapOf(
                    "error" to "read_failed",
                    "displayName" to cleanName,
                )
            var total = 0L
            input.use { src ->
                FileOutputStream(tempFile).use { dst ->
                    val buf = ByteArray(16 * 1024)
                    while (true) {
                        val read = src.read(buf)
                        if (read <= 0) break
                        total += read
                        if (total > MAX_BYTES) {
                            tempFile.delete()
                            return mapOf(
                                "error" to "file_too_large",
                                "displayName" to cleanName,
                            )
                        }
                        dst.write(buf, 0, read)
                    }
                    dst.flush()
                }
            }
            if (total == 0L) {
                tempFile.delete()
                return mapOf("error" to "read_failed", "displayName" to cleanName)
            }

            val detectedExt = detectSupportedExtension(tempFile, cleanName, mimeHint)
            if (detectedExt == null) {
                tempFile.delete()
                return mapOf(
                    "error" to "unsupported_format",
                    "displayName" to cleanName,
                )
            }

            val baseTitle = stripKnownExtension(cleanName)
            val finalFile = File(inboxDir, "${UUID.randomUUID()}_${baseTitle}$detectedExt")
            if (!tempFile.renameTo(finalFile)) {
                tempFile.copyTo(finalFile, overwrite = true)
                tempFile.delete()
            }

            return mapOf(
                "path" to finalFile.absolutePath,
                "displayName" to baseTitle,
                "extension" to detectedExt,
            )
        } catch (_: Exception) {
            tempFile.delete()
            return mapOf(
                "error" to "read_failed",
                "displayName" to cleanName,
            )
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

    private fun detectSupportedExtension(
        file: File,
        fileName: String,
        mimeHint: String?,
    ): String? {
        val header = ByteArray(4096)
        val n = file.inputStream().use { it.read(header) }
        if (n <= 0) return null

        // 1. PDF magic header `%PDF-` (sometimes preceded by whitespace/BOM within first 1KB)
        val prefixAscii = String(header, 0, minOf(n, 1024), Charsets.ISO_8859_1)
        if (prefixAscii.contains("%PDF-")) {
            return ".pdf"
        }

        // 2. ZIP header `PK\x03\x04`: accept ONLY valid EPUB, reject .docx/.pptx/.xlsx/zip
        if (n >= 4 &&
            header[0] == 0x50.toByte() &&
            header[1] == 0x4B.toByte() &&
            header[2] == 0x03.toByte() &&
            header[3] == 0x04.toByte()
        ) {
            return try {
                ZipFile(file).use { zip ->
                    val hasContainer = zip.getEntry("META-INF/container.xml") != null
                    val mimeEntry = zip.getEntry("mimetype")
                    val isEpubMime = mimeEntry != null && zip.getInputStream(mimeEntry).use {
                        String(it.readBytes(), Charsets.UTF_8).contains("epub")
                    }
                    if (hasContainer || isEpubMime) ".epub" else null
                }
            } catch (_: Exception) {
                null
            }
        }

        // 3. Plain text: `.txt` extension or `text/plain` without binary NUL bytes
        val lowerName = fileName.lowercase()
        val isTxtHint = lowerName.endsWith(".txt") || mimeHint == "text/plain"
        val hasBinaryNul = (0 until n).any { header[it] == 0.toByte() }
        if (isTxtHint && !hasBinaryNul) {
            return ".txt"
        }

        return null
    }

    private fun stripKnownExtension(name: String): String {
        val dot = name.lastIndexOf('.')
        return if (dot > 0) name.substring(0, dot).trim() else name.trim()
    }
}
