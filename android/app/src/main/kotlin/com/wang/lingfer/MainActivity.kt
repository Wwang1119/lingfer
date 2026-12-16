package com.wang.lingfer

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Collections
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val worker = Executors.newCachedThreadPool()
    private val pendingIncomingEvents =
        Collections.synchronizedList(mutableListOf<Map<String, Any?>>())
    private var incomingChannel: MethodChannel? = null

    // Events are queued natively until Dart drains `consumePendingEvents` once, so
    // files arriving before the Dart handler is attached are never dropped by the
    // 1-slot platform channel buffer (parity with iOS `IncomingFileBridge`).
    @Volatile private var incomingDartReady = false

    private val isDevChannelEnabled: Boolean
        get() = ((applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0) ||
            resources.getBoolean(R.bool.lingfer_dev_channel)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureSeedKeyIfAllowed(intent)
        captureIncomingIntentIfPresent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureSeedKeyIfAllowed(intent)
        captureIncomingIntentIfPresent(intent)
    }

    private fun captureSeedKeyIfAllowed(incoming: Intent?) {
        if (!isDevChannelEnabled) return
        val seedKey = incoming?.getStringExtra("lingfer_seed_deepseek_key")?.trim()
        if (!seedKey.isNullOrEmpty()) {
            SecureDevStore.write(applicationContext, "dev_deepseek_api_key", seedKey)
            incoming.removeExtra("lingfer_seed_deepseek_key")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PDFBoxResourceLoader.init(applicationContext)

        if (isDevChannelEnabled) {
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/secure_dev_store")
                .setMethodCallHandler { call, result ->
                    val k = call.argument<String>("key") ?: ""
                    when (call.method) {
                        "writeSecret" -> {
                            SecureDevStore.write(
                                applicationContext,
                                k,
                                call.argument<String>("value") ?: "",
                            )
                            result.success(null)
                        }
                        "readSecret" -> result.success(SecureDevStore.read(applicationContext, k))
                        else -> result.notImplemented()
                    }
                }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/secure_auth_store")
            .setMethodCallHandler { call, result ->
                val k = call.argument<String>("key") ?: ""
                when (call.method) {
                    "writeSecret" -> {
                        SecureAuthStore.write(
                            applicationContext,
                            k,
                            call.argument<String>("value") ?: "",
                        )
                        result.success(null)
                    }
                    "readSecret" -> result.success(SecureAuthStore.read(applicationContext, k))
                    "deleteSecret" -> {
                        if (k.isNotEmpty()) {
                            SecureAuthStore.delete(applicationContext, k)
                        }
                        result.success(null)
                    }
                    "clearAll" -> {
                        SecureAuthStore.clearAll(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/incoming_files")
            .also { incomingChannel = it }
            .setMethodCallHandler { call, result ->
                if (call.method == "consumePendingEvents") {
                    val snapshot = ArrayList<Map<String, Any?>>()
                    synchronized(pendingIncomingEvents) {
                        snapshot.addAll(pendingIncomingEvents)
                        pendingIncomingEvents.clear()
                        incomingDartReady = true
                    }
                    result.success(snapshot)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/vision_ocr")
            .setMethodCallHandler { call, result ->
                if (call.method == "recognizeText") {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("bad_args", "Missing image path", null)
                        return@setMethodCallHandler
                    }
                    recognizeImageText(path, result)
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/pdf_kit")
            .setMethodCallHandler { call, result ->
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("bad_args", "Missing PDF path", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "extractPagesText" -> extractPdfText(path, result)
                    "getPageCount" -> getPdfPageCount(path, result)
                    "getDocumentPageSizes" -> {
                        worker.execute {
                            try {
                                val sizes = PdfPageLayoutExtractor.getDocumentPageSizes(path)
                                runOnUiThread { result.success(sizes) }
                            } catch (err: Exception) {
                                runOnUiThread { result.error("invalid_pdf", err.localizedMessage, null) }
                            }
                        }
                    }
                    "extractPageWords" -> {
                        val pageIndex = call.argument<Int>("pageIndex") ?: 0
                        val language = call.argument<String>("language") ?: "en"
                        worker.execute {
                            try {
                                val data = PdfPageLayoutExtractor.extractPageWords(path, pageIndex, language)
                                runOnUiThread { result.success(data) }
                            } catch (err: Exception) {
                                runOnUiThread { result.error("invalid_page", err.localizedMessage, null) }
                            }
                        }
                    }
                    "renderPagePng" -> {
                        val pageIndex = call.argument<Int>("pageIndex") ?: 0
                        val width = call.argument<Double>("width") ?: 1080.0
                        renderPdfPagePng(path, pageIndex, width.toInt(), result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun captureIncomingIntentIfPresent(incoming: Intent?) {
        val uri = IncomingFileInbox.extractUri(incoming) ?: return
        val mimeHint = incoming?.type
        // Clear action so configuration changes do not re-import the same Intent
        incoming?.action = Intent.ACTION_MAIN
        incoming?.data = null

        worker.execute {
            val event = IncomingFileInbox.stageAndValidate(applicationContext, uri, mimeHint)
            runOnUiThread {
                val ch = incomingChannel
                if (ch != null && incomingDartReady) {
                    ch.invokeMethod("onIncomingEvent", event)
                } else {
                    pendingIncomingEvents.add(event)
                }
            }
        }
    }

    private fun recognizeImageText(path: String, result: MethodChannel.Result) {
        try {
            val image = InputImage.fromFilePath(applicationContext, Uri.fromFile(File(path)))
            val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
            recognizer.process(image)
                .addOnSuccessListener { visionText ->
                    recognizer.close()
                    result.success(visionText.text)
                }
                .addOnFailureListener { err ->
                    recognizer.close()
                    result.error("ocr_failed", err.localizedMessage, null)
                }
        } catch (err: Exception) {
            result.error("no_image", err.localizedMessage, null)
        }
    }

    private fun extractPdfText(path: String, result: MethodChannel.Result) {
        worker.execute {
            try {
                PDDocument.load(File(path)).use { doc ->
                    val stripper = PDFTextStripper()
                    val pages = ArrayList<String>(doc.numberOfPages)
                    for (pageNum in 1..doc.numberOfPages) {
                        stripper.startPage = pageNum
                        stripper.endPage = pageNum
                        pages.add(stripper.getText(doc) ?: "")
                    }
                    val info = doc.documentInformation
                    val payload = mapOf(
                        "title" to (info?.title ?: ""),
                        "author" to (info?.author ?: ""),
                        "pages" to pages,
                    )
                    runOnUiThread { result.success(payload) }
                }
            } catch (err: Exception) {
                runOnUiThread { result.error("invalid_pdf", err.localizedMessage, null) }
            }
        }
    }

    private fun getPdfPageCount(path: String, result: MethodChannel.Result) {
        try {
            ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                PdfRenderer(pfd).use { renderer ->
                    result.success(renderer.pageCount)
                }
            }
        } catch (err: Exception) {
            result.error("invalid_pdf", err.localizedMessage, null)
        }
    }

    private fun renderPdfPagePng(
        path: String,
        pageIndex: Int,
        targetWidth: Int,
        result: MethodChannel.Result,
    ) {
        worker.execute {
            try {
                ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                    PdfRenderer(pfd).use { renderer ->
                        if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
                            runOnUiThread { result.error("invalid_page", "Out of bounds", null) }
                            return@execute
                        }
                        renderer.openPage(pageIndex).use { page ->
                            val w = maxOf(360, targetWidth)
                            val h = maxOf(1, (w.toFloat() * page.height / maxOf(1, page.width)).toInt())
                            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                            bitmap.eraseColor(Color.WHITE)
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val out = ByteArrayOutputStream()
                            bitmap.compress(Bitmap.CompressFormat.PNG, 92, out)
                            bitmap.recycle()
                            val bytes = out.toByteArray()
                            runOnUiThread { result.success(bytes) }
                        }
                    }
                }
            } catch (err: Exception) {
                runOnUiThread { result.error("render_failed", err.localizedMessage, null) }
            }
        }
    }
}
