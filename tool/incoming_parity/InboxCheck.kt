package com.wang.lingfer

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.io.IOException
import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

fun main() {
    val base = Files.createTempDirectory("lingfer-stage").toFile()
    val folder = File(base, "incoming_imports")
    val text = "Chapter 1\nA sentence.".toByteArray()
    val longName = "夜".repeat(80) + ".txt"
    fun stage(name: String, bytes: ByteArray, limit: Long = 8192) =
        IncomingDocument.stage(bytes.inputStream(), name, null, base, limit)
    fun zip(name: String) = ByteArrayOutputStream().run {
        ZipOutputStream(this).use {
            it.putNextEntry(ZipEntry(name))
            it.write(text)
            it.closeEntry()
        }
        toByteArray()
    }
    try {
        val cases = listOf(
            Triple(longName, text, ".txt"),
            Triple("utf16le.txt", "\uFEFFChapter 1\n语渡".toByteArray(Charsets.UTF_16LE), ".txt"),
            Triple("utf16be.txt", "\uFEFFChapter 1\n语渡".toByteArray(Charsets.UTF_16BE), ".txt"),
            Triple("manual.txt", "A passage about %PDF-1.7 headers".toByteArray(), ".txt"),
            Triple("paper.v2.dat", " %PDF-1.7\n".toByteArray(), ".pdf"),
            Triple("sample.epub", zip("META-INF/container.xml"), ".epub"),
        )
        for ((name, bytes, extension) in cases) {
            val outcome = stage(name, bytes)
            val file = File(outcome["path"] as String)
            check(file.canonicalFile.parentFile == folder.canonicalFile)
            check(file.name.length < 50 && file.name.endsWith(extension))
            check(file.readBytes().contentEquals(bytes))
            check(outcome["displayName"] == name.removeSuffix(extension))
            check(file.delete())
        }
        check(stage("doc.epub", zip("word/document.xml"))["error"] == "unsupported_format")
        check(stage("utf32.txt", byteArrayOf(-1, -2, 0, 0, 65, 0, 0, 0))["error"] == "unsupported_format")
        check(stage("truncated.txt", byteArrayOf(-2, -1, 65))["error"] == "unsupported_format")
        check(stage("binary.txt", byteArrayOf(0, 1, 2))["error"] == "unsupported_format")
        check(stage("empty.txt", byteArrayOf())["error"] == "read_failed")
        check(stage("too-big.txt", text, 5)["error"] == "file_too_large")
        val throwing = object : InputStream() {
            override fun read(): Int = throw IOException("simulated interrupted share")
        }
        check(runCatching { IncomingDocument.stage(throwing, longName, null, base) }.isFailure)
        check(folder.listFiles()!!.isEmpty())
        val downloads = File(base, "Downloads").apply { mkdir() }
        val original = File(downloads, "story.txt").apply { writeBytes(text) }
        val privateCopy = File(base, "local.txt").apply { writeBytes(text) }
        val symlink = File(downloads, "link.txt")
        Files.createSymbolicLink(symlink.toPath(), privateCopy.toPath())
        check(IncomingDocument.sharedFile(original, downloads) != null)
        check(IncomingDocument.sharedFile(privateCopy, downloads) == null)
        check(IncomingDocument.sharedFile(symlink, downloads) == null)
        check(original.readBytes().contentEquals(text))
        println("Android staging checks passed")
        checkLegacyCopy(base)
    } finally {
        base.deleteRecursively()
    }
}
