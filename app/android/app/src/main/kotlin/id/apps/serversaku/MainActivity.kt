package id.apps.serversaku

import android.content.ContentValues
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.graphics.pdf.PdfRenderer
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.ParcelFileDescriptor
import android.app.StatusBarManager
import android.provider.MediaStore
import android.speech.tts.TextToSpeech
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.Locale

class MainActivity : FlutterActivity() {
    companion object {
        private const val FOLDER_NAME = "MyServer"
        private val RELATIVE_PATH = Environment.DIRECTORY_DOWNLOADS + "/MyServer"
        private const val GUIDE_NAME = "Panduan.txt"
        private const val GUIDE_TEXT =
            "Folder ini berisi file hasil dari asisten AI MyServer. " +
                "File juga bisa dibuka langsung dari bubble chat di aplikasi."
    }

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSpeech: String? = null

    private fun speak(text: String) {
        val engine = tts
        if (engine == null) {
            pendingSpeech = text
            tts = TextToSpeech(this) { status ->
                if (status == TextToSpeech.SUCCESS) {
                    ttsReady = true
                    val language = Locale("id", "ID")
                    val available = tts?.isLanguageAvailable(language) ?: -1
                    tts?.language =
                        if (available >= TextToSpeech.LANG_AVAILABLE) language else Locale.US
                    tts?.setSpeechRate(0.95f)
                    pendingSpeech?.let {
                        tts?.speak(it, TextToSpeech.QUEUE_FLUSH, null, "serversaku")
                    }
                    pendingSpeech = null
                }
            }
            return
        }
        if (!ttsReady) {
            pendingSpeech = text
            return
        }
        engine.stop()
        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "serversaku")
    }

    private fun safeName(name: String): String {
        val base = name.substringAfterLast('/').substringAfterLast('\\').trim()
        val cleaned = base.replace(Regex("[\\/:*?\"<>|]"), "_")
        return cleaned.ifEmpty { "file_${System.currentTimeMillis()}" }
    }

    private fun mimeType(name: String): String = when (name.substringAfterLast('.').lowercase()) {
        "png" -> "image/png"
        "jpg", "jpeg" -> "image/jpeg"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "pdf" -> "application/pdf"
        "mp4" -> "video/mp4"
        "webm" -> "video/webm"
        "txt", "log", "md", "csv" -> "text/plain"
        "json" -> "application/json"
        "html", "htm" -> "text/html"
        "doc", "docx" -> "application/msword"
        "xls", "xlsx" -> "application/vnd.ms-excel"
        "ppt", "pptx" -> "application/vnd.ms-powerpoint"
        "zip" -> "application/zip"
        else -> "application/octet-stream"
    }

    private fun legacyFolder(): File {
        val downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        val dir = File(downloads, FOLDER_NAME)
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    /** Pastikan folder "Download/Server Saku" terlihat di file manager. */
    private fun ensureOutputFolder() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val resolver = contentResolver
            val selection = "${MediaStore.MediaColumns.RELATIVE_PATH}=? AND ${MediaStore.MediaColumns.DISPLAY_NAME}=?"
            val args = arrayOf(RELATIVE_PATH, GUIDE_NAME)
            val cursor = resolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.MediaColumns._ID),
                selection,
                args,
                null,
            )
            cursor?.use {
                if (it.count > 0) return
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, GUIDE_NAME)
                put(MediaStore.MediaColumns.MIME_TYPE, "text/plain")
                put(MediaStore.MediaColumns.RELATIVE_PATH, RELATIVE_PATH)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return
            resolver.openOutputStream(uri)?.use { it.write(GUIDE_TEXT.toByteArray()) }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } else {
            val guide = File(legacyFolder(), GUIDE_NAME)
            if (!guide.exists()) guide.writeText(GUIDE_TEXT)
        }
    }

    /** Salin file lokal ke Download/Server Saku dan kembalikan URI-nya. */
    private fun copyToDownloads(localPath: String?, rawName: String?): String? {
        if (localPath.isNullOrBlank() || rawName.isNullOrBlank()) return null
        val source = File(localPath)
        if (!source.exists()) return null
        val name = safeName(rawName)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val resolver = contentResolver
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType(name))
                put(MediaStore.MediaColumns.RELATIVE_PATH, RELATIVE_PATH)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return null
            try {
                resolver.openOutputStream(uri)?.use { out ->
                    FileInputStream(source).use { input -> input.copyTo(out, 64 * 1024) }
                } ?: return null
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                uri.toString()
            } catch (e: Exception) {
                resolver.delete(uri, null, null)
                null
            }
        } else {
            val target = File(legacyFolder(), name)
            try {
                FileInputStream(source).use { input ->
                    FileOutputStream(target).use { out -> input.copyTo(out, 64 * 1024) }
                }
                sendBroadcast(Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(target)))
                target.absolutePath
            } catch (_: Exception) {
                null
            }
        }
    }

    private fun openFile(location: String?, displayName: String?) {
        if (location.isNullOrBlank()) return
        val uri: Uri = if (location.startsWith("content://") || location.startsWith("file://")) {
            Uri.parse(location)
        } else {
            val file = File(location)
            if (!file.exists()) return
            FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        }
        val type = mimeType(displayName ?: location)
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, type)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(intent)
    }

    private fun cacheBitmap(bitmap: Bitmap, prefix: String): String? {
        val file = File(cacheDir, "${prefix}_${System.currentTimeMillis()}.jpg")
        return try {
            FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 82, it) }
            file.absolutePath
        } catch (_: Exception) {
            null
        }
    }

    private fun videoThumbnail(path: String?): String? {
        if (path.isNullOrBlank()) return null
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            val bitmap = retriever.getFrameAtTime(500_000)
                ?: retriever.getFrameAtTime(0)
                ?: return null
            cacheBitmap(bitmap, "video_thumb")
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun pdfThumbnail(path: String?): String? {
        if (path.isNullOrBlank() || Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return null
        var descriptor: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        var page: PdfRenderer.Page? = null
        return try {
            descriptor = ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY)
            renderer = PdfRenderer(descriptor)
            if (renderer.pageCount == 0) return null
            page = renderer.openPage(0)
            val scale = 2f
            val bitmap = Bitmap.createBitmap(
                (page.width * scale).toInt().coerceAtLeast(1),
                (page.height * scale).toInt().coerceAtLeast(1),
                Bitmap.Config.ARGB_8888,
            )
            bitmap.eraseColor(android.graphics.Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
            cacheBitmap(bitmap, "pdf_thumb")
        } catch (_: Exception) {
            null
        } finally {
            try {
                page?.close()
                renderer?.close()
                descriptor?.close()
            } catch (_: Exception) {
            }
        }
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        intent?.getStringExtra("widget_target")?.let { target ->
            getSharedPreferences("serversaku_widget", MODE_PRIVATE)
                .edit()
                .putString("pending_target", target)
                .apply()
            intent.removeExtra("widget_target")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "id.apps.serversaku/platform"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startForeground" -> {
                    val intent = Intent(this, ServerSakuService::class.java)
                        .setAction(ServerSakuService.ACTION_START)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                    result.success(null)
                }
                "stopForeground" -> {
                    stopService(Intent(this, ServerSakuService::class.java))
                    result.success(null)
                }
                "systemAccent" -> {
                    var color: Int? = null
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val id = resources.getIdentifier(
                            "system_accent1_500",
                            "color",
                            "android"
                        )
                        if (id != 0) color = getColor(id)
                    }
                    result.success(color)
                }
                "updateWidget" -> {
                    @Suppress("UNCHECKED_CAST")
                    val data = call.arguments as? Map<String, Any?> ?: emptyMap()
                    ServerSakuWidget.update(this, data)
                    result.success(null)
                }
                "speak" -> {
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    if (text.isEmpty()) {
                        result.success(null)
                    } else {
                        speak(text)
                        result.success(null)
                    }
                }
                "stopSpeak" -> {
                    pendingSpeech = null
                    tts?.stop()
                    result.success(null)
                }
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                "ensureOutputFolder" -> {
                    try {
                        ensureOutputFolder()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("folder", e.message, null)
                    }
                }
                "copyToDownloads" -> {
                    try {
                        result.success(
                            copyToDownloads(
                                call.argument<String>("path"),
                                call.argument<String>("name"),
                            )
                        )
                    } catch (e: Exception) {
                        result.error("copy", e.message, null)
                    }
                }
                "openFile" -> {
                    try {
                        openFile(
                            call.argument<String>("location"),
                            call.argument<String>("name"),
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("open", e.message, null)
                    }
                }
                "consumeWidgetTarget" -> {
                    val prefs = getSharedPreferences("serversaku_widget", MODE_PRIVATE)
                    val target = prefs.getString("pending_target", null)
                    prefs.edit().remove("pending_target").apply()
                    result.success(target)
                }
                "isTileSupported" -> {
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU)
                }
                "isTileAdded" -> result.success(ServerSakuTileService.isAdded(this))
                "requestAddTile" -> requestAddTile(result)
                "videoThumbnail" -> result.success(videoThumbnail(call.argument<String>("path")))
                "pdfThumbnail" -> result.success(pdfThumbnail(call.argument<String>("path")))
                else -> result.notImplemented()
            }
        }
    }

    private fun requestAddTile(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("unsupported")
            return
        }
        val manager = getSystemService(StatusBarManager::class.java)
        if (manager == null) {
            result.success("unsupported")
            return
        }
        try {
            val icon = Icon.createWithResource(this, R.mipmap.launcher_icon)
            manager.requestAddTileService(
                ServerSakuTileService.component(this),
                "MyServer",
                icon,
                mainExecutor,
            ) { code ->
                val text = when (code) {
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "already"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
                    StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "not_added"
                    else -> "error"
                }
                result.success(text)
            }
        } catch (e: Exception) {
            result.success("error")
        }
    }

    override fun onDestroy() {
        pendingSpeech = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }
}
