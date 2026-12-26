package com.wang.lingfer

import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.util.Locale

/** Only direct children of the three old app folders can be copied.
 * The caller supplies the original leaf, never a path or destination URI.
 */
internal data class LegacyOriginal(
    val folder: String,
    val leaf: String,
    val size: Long,
    val modified: Long,
) {
    private companion object {
        val blocked = Regex("""[/\\:\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]""")
        val formats = setOf(
            "docx", "doc", "rtf", "mobi", "azw3", "pptx", "xlsx",
            "jpeg", "jpg", "png", "heic", "heif", "webp", "tif", "tiff", "bmp", "gif",
        )
    }

    fun checked(support: File, documents: File): File {
        require(!leaf.startsWith('.') && !blocked.containsMatchIn(leaf))
        require(leaf.substringAfterLast('.', "").lowercase(Locale.ROOT) in formats)
        val root = when (folder) {
            "imported" -> File(support.canonicalFile, "Lingfer/ImportedBooks")
            "scans" -> File(support.canonicalFile, "Lingfer/ScanBooks")
            "documents" -> File(documents.absoluteFile.parentFile!!.canonicalFile, documents.name)
            else -> throw IllegalArgumentException()
        }
        val source = File(root, leaf)
        require(source.canonicalFile == source && source.isFile)
        require(size > 0 && source.length() == size && source.lastModified() / 1000 == modified)
        return source
    }

    /** No document-sized allocation, even for a large slide deck or scan. */
    fun copy(input: InputStream, output: OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            check(!Thread.currentThread().isInterrupted)
            val count = input.read(buffer)
            if (count < 0) break
            check(count > 0 && count <= size - total)
            output.write(buffer, 0, count)
            total += count
        }
        check(total == size)
        output.flush()
    }
}
