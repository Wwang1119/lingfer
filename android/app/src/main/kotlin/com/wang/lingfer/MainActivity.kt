package com.wang.lingfer

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import com.google.mlkit.vision.common.InputImage
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Collections
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var legacyExport: LegacyExport? = null
    private val ioWorker = Executors.newFixedThreadPool(2)
    private val inboxWorker = Executors.newSingleThreadExecutor()
    private val pdfWorker = Executors.newFixedThreadPool(2)
    private val pendingIncomingEvents =
        Collections.synchronizedList(mutableListOf<Map<String, Any?>>())
    private var incomingChannel: MethodChannel? = null

    // Events are queued natively until Dart drains `consumePendingEvents` once, so
    // files arriving before the Dart handler is attached are never dropped by the
    // 1-slot platform channel buffer (parity with iOS `IncomingFileBridge`).
    @Volatile private var incomingDartReady = false

    private val isDevChannelEnabled: Boolean
        get() = BuildConfig.BUILD_TYPE == "debug" ||
            resources.getBoolean(R.bool.lingfer_dev_channel)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureIncomingIntentIfPresent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureIncomingIntentIfPresent(intent)
    }

    @Suppress("DEPRECATION", "OVERRIDE_DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (legacyExport?.handle(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        legacyExport?.detach()
        legacyExport = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        inboxWorker.shutdownNow()
        pdfWorker.shutdownNow()
        ioWorker.shutdownNow()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        PDFBoxResourceLoader.init(applicationContext)

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        legacyExport = LegacyExport(this, ioWorker, messenger)
        if (isDevChannelEnabled) {
            MethodChannel(
                messenger,
                "lingfer/secure_dev_store",
                StandardMethodCodec.INSTANCE,
                messenger.makeBackgroundTaskQueue(),
            ).setMethodCallHandler { call, result ->
                try {
                    val key = call.argument<String>("key").orEmpty()
                    when (call.method) {
                        "readSecret" -> result.success(SecureDevStore.read(applicationContext, key))
                        "writeSecret" -> {
                            SecureDevStore.write(applicationContext, key, call.argument<String>("value").orEmpty())
                            result.success(null)
                        }
                        "clearAll" -> {
                            SecureDevStore.clearAll(applicationContext)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("dev_store_unavailable", "调试配置暂不可用", null)
                }
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "lingfer/app_metadata")
            .setMethodCallHandler { call, result ->
                if (call.method == "getVersionInfo") {
                    try {
                        val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(
                                packageName,
                                PackageManager.PackageInfoFlags.of(0),
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val buildCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pkgInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            pkgInfo.versionCode.toLong()
                        }
                        result.success(
                            mapOf(
                                "version" to pkgInfo.versionName.orEmpty(),
                                "buildNumber" to buildCode.toString(),
                            ),
                        )
                    } catch (_: Exception) {
                        result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(
            messenger,
            "lingfer/secure_auth_store",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            try {
                val key = call.argument<String>("key").orEmpty()
                when (call.method) {
                    "readSecret" -> result.success(SecureAuthStore.read(applicationContext, key))
                    "writeSecret" -> {
                        require(key.isNotBlank())
                        SecureAuthStore.write(applicationContext, key, call.argument<String>("value").orEmpty())
                        result.success(null)
                    }
                    "deleteSecret" -> {
                        require(key.isNotBlank())
                        SecureAuthStore.delete(applicationContext, key)
                        result.success(null)
                    }
                    "clearAll" -> {
                        SecureAuthStore.clearAll(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                result.error("secure_store_unavailable", "设备暂时无法保存登录状态", null)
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
                    recognizeImageText(path, call.argument<String>("language") ?: "auto", result)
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
                        pdfWorker.execute {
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
                        pdfWorker.execute {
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
        val uri = runCatching { IncomingFileInbox.extractUri(incoming) }.getOrNull() ?: return
        val mimeHint = incoming?.type
        // Clear action/stream/clipData so Fold/rotation configuration changes do not re-import
        incoming?.action = Intent.ACTION_MAIN
        incoming?.data = null
        incoming?.removeExtra(Intent.EXTRA_STREAM)
        incoming?.clipData = null

        inboxWorker.execute {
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

    private fun recognizeImageText(path: String, language: String, result: MethodChannel.Result) {
        ioWorker.execute {
            try {
                val image = InputImage.fromFilePath(applicationContext, Uri.fromFile(File(path)))
                val recognizer = OcrScripts.create(language)
                if (recognizer == null) {
                    runOnUiThread {
                        if (!isDestroyed) result.error("UNSUPPORTED_LANGUAGE", "Script unavailable", null)
                    }
                    return@execute
                }
                try {
                    recognizer.process(image).addOnCompleteListener { task ->
                        recognizer.close()
                        if (isDestroyed) return@addOnCompleteListener
                        if (task.isSuccessful) {
                            result.success(task.result.text)
                        } else {
                            result.error("ocr_failed", "Could not recognize text", null)
                        }
                    }
                } catch (err: Exception) {
                    recognizer.close()
                    throw err
                }
            } catch (_: Exception) {
                runOnUiThread {
                    if (!isDestroyed) result.error("no_image", "Could not read image", null)
                }
            }
        }
    }

    private fun extractPdfText(path: String, result: MethodChannel.Result) {
        pdfWorker.execute {
            try {
                PDDocument.load(File(path)).use { doc ->
                    require(doc.numberOfPages > 0) { "Empty PDF" }
                    val pages = PdfTextPages.extract(doc)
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
        pdfWorker.execute {
            try {
                ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                    PdfRenderer(pfd).use { renderer ->
                        val count = renderer.pageCount
                        runOnUiThread { result.success(count) }
                    }
                }
            } catch (err: Exception) {
                runOnUiThread { result.error("invalid_pdf", err.localizedMessage, null) }
            }
        }
    }

    private fun renderPdfPagePng(
        path: String,
        pageIndex: Int,
        targetWidth: Int,
        result: MethodChannel.Result,
    ) {
        pdfWorker.execute {
            try {
                ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                    PdfRenderer(pfd).use { renderer ->
                        if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
                            runOnUiThread { result.error("invalid_page", "Out of bounds", null) }
                            return@execute
                        }
                        renderer.openPage(pageIndex).use { page ->
                            val size = PdfRenderSize.fit(page.width, page.height, targetWidth)
                            val bitmap = Bitmap.createBitmap(size.width, size.height, Bitmap.Config.ARGB_8888)
                            val bytes = try {
                                bitmap.eraseColor(Color.WHITE)
                                page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                                ByteArrayOutputStream().use { out ->
                                    check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, out))
                                    out.toByteArray()
                                }
                            } finally {
                                bitmap.recycle()
                            }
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
