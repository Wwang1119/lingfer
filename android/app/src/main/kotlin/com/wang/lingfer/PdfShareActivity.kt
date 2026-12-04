package com.wang.lingfer

import android.app.Activity
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Process
import android.provider.OpenableColumns
import android.widget.TextView
import android.widget.Toast
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

/** Receives a single, explicitly granted document from an Android file/share action. */
class PdfShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(TextView(this).apply {
            text = "正在导入 PDF…"
            setPadding(48, 40, 48, 40)
        })
        val uri = try {
            PdfShareInbox.grantedPdf(this, intent)
        } catch (_: RuntimeException) {
            null
        }
        if (uri == null) {
            fail("语渡没有收到可读取的 PDF，请从文件来源重新打开或分享。")
            return
        }
        try {
            imports.execute {
                try {
                    if (isFinishing || isDestroyed) return@execute
                    val path = PdfShareInbox.copyPdf(applicationContext, uri)
                    if (isFinishing || isDestroyed) return@execute
                    PdfShareInbox.enqueue(applicationContext, path)
                    runOnUiThread {
                        if (!isFinishing && !isDestroyed) {
                            startActivity(Intent(this, MainActivity::class.java)
                                .setAction(OPEN_IMPORTED_PDF)
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                                    or Intent.FLAG_ACTIVITY_SINGLE_TOP))
                            finish()
                        }
                    }
                } catch (error: PdfShareException) {
                    runOnUiThread { fail(error.message ?: "资料未能导入，请重试。") }
                } catch (_: Exception) {
                    runOnUiThread { fail("资料未能导入，请确认文件完整后重试。") }
                }
            }
        } catch (_: RejectedExecutionException) {
            fail("正在导入其他资料，请稍后重试。")
        }
    }

    private fun fail(message: String) {
        if (isFinishing || isDestroyed) return
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        finish()
    }

    companion object {
        internal const val OPEN_IMPORTED_PDF = "com.wang.lingfer.OPEN_IMPORTED_PDF"
        private val imports = ThreadPoolExecutor(
            1, 1, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(4)
        )
    }
}

private class PdfShareException(message: String) : IOException(message)

internal object PdfShareInbox {
    private const val MAX_SIZE = 100L * 1024 * 1024
    private const val PDF_TYPE = "application/pdf"
    private const val QUEUE_KEY = "pending"
    private val invalidName = Regex("""[\\/:*?"<>|\p{Cntrl}\p{Cf}]""")
    private val pdfHeader = "%PDF-".encodeToByteArray()

    @Suppress("DEPRECATION")
    internal fun sharedUri(intent: Intent): Uri? {
        if (!PDF_TYPE.equals(intent.type, ignoreCase = true)) return null
        if (intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION == 0) return null
        val uri = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                val clip = intent.clipData
                if (clip != null && clip.itemCount != 1) return null
                val stream = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                val clippedUri = clip?.getItemAt(0)?.uri
                if (stream != null && clippedUri != null && stream != clippedUri) return null
                stream ?: clippedUri
            }
            else -> return null
        }
        if (uri?.scheme != ContentResolver.SCHEME_CONTENT) return null
        val authority = uri.authority ?: return null
        if (authority.isEmpty() || authority.contains('@')) return null
        if (uri.pathSegments.any { segment ->
                segment.contains('\\') || segment.split('/').any { it == "." || it == ".." }
            }) return null
        return uri
    }

    @Suppress("DEPRECATION")
    fun grantedPdf(context: Context, intent: Intent): Uri? {
        val uri = sharedUri(intent) ?: return null
        val authority = uri.authority ?: return null
        val packageName = context.packageName
        if (authority == packageName || authority.startsWith("$packageName.")) return null
        val ownProviders = context.packageManager.getPackageInfo(packageName, PackageManager.GET_PROVIDERS)
            .providers.orEmpty()
        if (ownProviders.any { authority in it.authority.orEmpty().split(';') }) return null
        val granted = context.checkUriPermission(
            uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION
        )
        return uri.takeIf { granted == PackageManager.PERMISSION_GRANTED }
    }

    internal fun safeFileName(name: String): String {
        val stem = name.trim().replace(Regex("""\.pdf$""", RegexOption.IGNORE_CASE), "")
            .replace(invalidName, "_").trim().trim('.').trim().ifEmpty { "共享资料" }
        val end = stem.offsetByCodePoints(0, minOf(60, stem.codePointCount(0, stem.length)))
        return "${stem.substring(0, end)}.pdf"
    }

    fun copyPdf(context: Context, uri: Uri): String {
        val resolver = context.contentResolver
        var name = ""
        try {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
                ?.use { query ->
                    if (query.moveToFirst()) {
                        val nameIndex = query.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (nameIndex >= 0 && !query.isNull(nameIndex)) name = query.getString(nameIndex)
                        val sizeIndex = query.getColumnIndex(OpenableColumns.SIZE)
                        if (sizeIndex >= 0 && !query.isNull(sizeIndex) && query.getLong(sizeIndex) > MAX_SIZE) {
                            throw PdfShareException("PDF 超过 100 MB，无法导入。")
                        }
                    }
                }
        } catch (_: RuntimeException) {
            // Metadata is optional. The granted stream still has to pass validation.
        }
        val importRoot = File(context.filesDir, "Lingfer/ImportedBooks/shared")
        if (!importRoot.isDirectory && !importRoot.mkdirs()) throw IOException("Import directory unavailable")
        val temporary = File.createTempFile("pdf-share-", ".part", importRoot)
        val digest = MessageDigest.getInstance("SHA-256")
        try {
            val stream = resolver.openInputStream(uri) ?: throw IOException("PDF stream unavailable")
            stream.buffered().use { input ->
                input.mark(1024)
                val header = ByteArray(1024)
                var read = 0
                while (read < header.size) {
                    val count = input.read(header, read, header.size - read)
                    if (count <= 0) break
                    read += count
                }
                if ((0..(read - pdfHeader.size)).none { offset ->
                        pdfHeader.indices.all { header[offset + it] == pdfHeader[it] }
                    }) throw PdfShareException("这份资料的内容不是有效的 PDF。")
                input.reset()
                temporary.outputStream().buffered().use { output ->
                    var total = 0L
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val count = input.read(buffer)
                        if (count == -1) break
                        total += count
                        if (total > MAX_SIZE) throw PdfShareException("PDF 超过 100 MB，无法导入。")
                        output.write(buffer, 0, count)
                        digest.update(buffer, 0, count)
                    }
                }
            }
            val folder = File(importRoot, digest.digest().joinToString("") { "%02x".format(it) })
            if (!folder.isDirectory && !folder.mkdir()) throw IOException("Import directory unavailable")
            val existing = folder.listFiles()?.firstOrNull { it.isFile && it.extension == "pdf" }
            if (existing != null) return existing.absolutePath
            val target = File(folder, safeFileName(name))
            if (!temporary.renameTo(target)) throw IOException("PDF could not be stored")
            return target.absolutePath
        } finally {
            temporary.delete()
        }
    }

    private fun preferences(context: Context) = context.getSharedPreferences("shared_pdf_inbox", Context.MODE_PRIVATE)

    @Synchronized
    fun pending(context: Context): List<String> {
        val stored = JSONArray(preferences(context).getString(QUEUE_KEY, "[]"))
        return List(stored.length()) { stored.getString(it) }
    }

    @Synchronized
    fun enqueue(context: Context, path: String) {
        val paths = pending(context).filterNot { it == path } + path
        if (!preferences(context).edit().putString(QUEUE_KEY, JSONArray(paths).toString()).commit()) {
            throw IOException("PDF inbox could not be saved")
        }
    }

    @Synchronized
    fun acknowledge(context: Context, path: String) {
        val paths = pending(context).filterNot { it == path }
        preferences(context).edit().putString(QUEUE_KEY, JSONArray(paths).toString()).apply()
    }
}

internal class PdfShareChannel(context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "lingfer/file_open")

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pendingSharedPdfs" -> result.success(PdfShareInbox.pending(context))
                "acknowledgeSharedPdf" -> {
                    (call.arguments as? String)?.let { PdfShareInbox.acknowledge(context, it) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun notifyReady() = channel.invokeMethod("sharedPdfReady", null)

    fun close() = channel.setMethodCallHandler(null)
}
