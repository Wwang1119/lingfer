package com.wang.lingfer

import java.io.File
import java.io.InputStream
import java.util.UUID
import java.util.zip.ZipFile

/** All user-visible text is metadata only. Staged files always have app-generated names. */
internal object IncomingDocument {
    private const val MAX_BYTES = 150L * 1024L * 1024L
    private val unsafeChars = Regex("""[\\/:*?"<>|\p{Cntrl}\p{Cf}]""")

    fun sharedFile(source: File, root: File): File? {
        val file = source.canonicalFile
        val prefix = root.canonicalPath + File.separator
        if (!file.path.startsWith(prefix) || !file.isFile) return null
        if (file.path.removePrefix(prefix).startsWith("Android/", ignoreCase = true)) return null
        return file
    }

    fun stage(
        input: InputStream,
        rawName: String,
        mimeHint: String?,
        cache: File,
        limit: Long = MAX_BYTES,
    ): Map<String, Any?> {
        val name = rawName.take(300).replace(unsafeChars, "_").trim().ifEmpty { "导入文档" }
        fun failure(error: String) = mapOf("error" to error, "displayName" to name)
        val folder = File(cache.canonicalFile, "incoming_imports")
        if (folder != folder.canonicalFile || (!folder.isDirectory && !folder.mkdirs())) {
            return failure("read_failed")
        }
        val temp = File.createTempFile("incoming-", ".part", folder)
        try {
            var total = 0L
            temp.outputStream().use { output ->
                val buffer = ByteArray(64 * 1024)
                while (!Thread.currentThread().isInterrupted) {
                    val count = input.read(buffer)
                    if (count == -1) break
                    if (count <= 0) return failure("read_failed")
                    total += count
                    if (total > limit) return failure("file_too_large")
                    output.write(buffer, 0, count)
                }
            }
            if (total == 0L || Thread.currentThread().isInterrupted) return failure("read_failed")
            val ext = detectSupportedExtension(temp, name, mimeHint) ?: return failure("unsupported_format")
            val destination = File(folder, UUID.randomUUID().toString() + ext)
            if (!temp.renameTo(destination)) return failure("read_failed")
            val base = name.replace(Regex("(?i)[.](epub|txt|pdf)$"), "").trim().ifEmpty { "导入文档" }
            return mapOf("path" to destination.absolutePath, "displayName" to base, "extension" to ext)
        } finally {
            temp.delete()
        }
    }

    private fun detectSupportedExtension(
        file: File,
        fileName: String,
        mimeHint: String?,
    ): String? {
        val header = ByteArray(8192)
        val n = file.inputStream().use { it.read(header) }
        if (n <= 0) return null

        // 1. ZIP header `PK\x03\x04`: accept ONLY valid EPUB, reject .docx/.pptx/.xlsx/zip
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
                    val isEpubMime = mimeEntry != null && mimeEntry.size in 1..128L &&
                        zip.getInputStream(mimeEntry).bufferedReader(Charsets.UTF_8).use {
                            val text = CharArray(129)
                            val length = it.read(text)
                            length > 0 && String(text, 0, length).trim() == "application/epub+zip"
                        }
                    if (zip.getEntry("word/document.xml") == null && (hasContainer || isEpubMime)) ".epub" else null
                }
            } catch (_: Exception) {
                null
            }
        }

        // 2. A TXT manual can mention a PDF signature in the prose.
        val txt = fileName.endsWith(".txt", ignoreCase = true) || mimeHint == "text/plain"
        val prefix = String(header, 0, minOf(n, 1024), Charsets.ISO_8859_1)
        val pdf = prefix.indexOf("%PDF-")
        if (pdf >= 0 && (!txt || prefix.substring(0, pdf).removePrefix("\u00ef\u00bb\u00bf").isBlank())) {
            return ".pdf"
        }

        // 3. Only accept a BOM for UTF-16. Dart validates the full stream.
        if (!txt) return null
        val utf16 = n >= 2 && (
            (header[0] == 0xff.toByte() && header[1] == 0xfe.toByte()) ||
                (header[0] == 0xfe.toByte() && header[1] == 0xff.toByte())
            )
        if (utf16) {
            if (n < 4 || n % 2 != 0) return null
            if ((2 until n step 2).any { header[it] == 0.toByte() && header[it + 1] == 0.toByte() }) return null
            return ".txt"
        }
        if ((0 until n).none { header[it] == 0.toByte() }) return ".txt"
        return null
    }
}
