package com.wang.lingfer

import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.OutputStream
import java.nio.file.Files

internal fun checkLegacyCopy(base: File) {
    val support = File(base, "Application Support")
    val folder = File(support, "Lingfer/ImportedBooks").apply { mkdirs() }
    val docs = File(base, "Documents").apply { mkdirs() }
    val data = ByteArray(170_043) { (it % 173).toByte() }
    val original = File(folder, "5ed309af_全 文.DOCX").apply { writeBytes(data) }
    val reference = LegacyOriginal("imported", original.name, data.size.toLong(), original.lastModified() / 1000)
    check(reference.checked(support, docs) == original.canonicalFile)
    fun rejects(ref: LegacyOriginal) = check(runCatching { ref.checked(support, docs) }.isFailure)
    rejects(reference.copy(folder = "documents"))
    rejects(reference.copy(folder = "other"))
    rejects(reference.copy(size = reference.size + 1))
    rejects(reference.copy(modified = reference.modified + 1))
    Files.createSymbolicLink(File(folder, "link.docx").toPath(), original.toPath())
    for (name in listOf("link.docx", ".private.docx", "x\u202e.docx", "cache.sqlite", "book.json",
        "sub/../" + original.name, "sub\\doc.docx", "sub:doc.docx")) {
        if (!name.contains('/') && name != "link.docx") File(folder, name).writeBytes(data)
        rejects(reference.copy(leaf = name))
    }
    Files.createSymbolicLink(File(support, "Lingfer/ScanBooks").toPath(), folder.toPath())
    rejects(reference.copy(folder = "scans"))
    val output = object : ByteArrayOutputStream() {
        override fun write(source: ByteArray, offset: Int, count: Int) {
            check(count <= 65536)
            super.write(source, offset, count)
        }
    }
    original.inputStream().use { reference.copy(it, output) }
    check(output.toByteArray().contentEquals(data))
    for (delta in listOf(1, -1)) {
        check(runCatching {
            reference.copy(data.copyOf(data.size + delta).inputStream(), ByteArrayOutputStream())
        }.isFailure)
    }
    val broken = object : OutputStream() {
        override fun write(b: Int) { throw IOException("full") }
    }
    check(runCatching { original.inputStream().use { reference.copy(it, broken) } }.isFailure)
    check(original.readBytes().contentEquals(data))
    println("Android preserved originals and bounded copy checks passed")
}
