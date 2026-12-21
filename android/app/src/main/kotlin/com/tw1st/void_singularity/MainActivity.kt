package com.tw1st.void_singularity

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.tw1st.void_singularity/native"
    private var methodChannel: MethodChannel? = null
    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    @Volatile private var ytdlpInitialized = false
    private var pendingSharedText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractSharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val shared = extractSharedText(intent)
        if (!shared.isNullOrBlank()) {
            methodChannel?.invokeMethod("onSharedUrl", shared)
        }
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val txt = intent.getStringExtra(Intent.EXTRA_TEXT)
            if (!txt.isNullOrBlank()) {
                pendingSharedText = txt
                return txt
            }
        }
        return null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedText" -> {
                    val txt = pendingSharedText
                    pendingSharedText = null
                    result.success(txt)
                }
                "shareAppApk" -> {
                    ioScope.launch {
                        try {
                            val src = File(applicationInfo.sourceDir)
                            val out = File(cacheDir, "VoidSingularity_v0.1.apk")
                            src.copyTo(out, overwrite = true)
                            withContext(Dispatchers.Main) {
                                shareFileUri(out, "application/vnd.android.package-archive", "Share Void Singularity APK")
                                result.success(true)
                            }
                        } catch (_: Throwable) {
                            withContext(Dispatchers.Main) { result.success(false) }
                        }
                    }
                }
                "shareFile" -> {
                    try {
                        val path = call.argument<String>("path") ?: ""
                        val mime = call.argument<String>("mime") ?: "*/*"
                        val file = File(path)
                        if (file.exists()) {
                            shareFileUri(file, mime, "Share Media")
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "openFile" -> {
                    try {
                        val path = call.argument<String>("path") ?: ""
                        val mime = call.argument<String>("mime") ?: "*/*"
                        val file = File(path)
                        if (file.exists()) {
                            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, mime)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(intent, "Open Media"))
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "openAppSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", packageName, null)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "ytdlpInit" -> {
                    ioScope.launch {
                        try {
                            ensureYtDlpInit()
                            val ver = try { YoutubeDL.getInstance().version(applicationContext) } catch (_: Throwable) { "bundled" }
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to true, "version" to (ver ?: "ready")))
                            }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                            }
                        }
                    }
                }
                "ytdlpUpdate" -> {
                    ioScope.launch {
                        try {
                            ensureYtDlpInit()
                            val status = YoutubeDL.getInstance().updateYoutubeDL(applicationContext, YoutubeDL.UpdateChannel._STABLE)
                            val ver = try { YoutubeDL.getInstance().version(applicationContext) } catch (_: Throwable) { "updated" }
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to true, "status" to (status?.name ?: "DONE"), "version" to (ver ?: "latest")))
                            }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                            }
                        }
                    }
                }
                "ytdlpFetchInfo" -> {
                    val url = call.argument<String>("url") ?: ""
                    ioScope.launch {
                        try {
                            ensureYtDlpInit()
                            val info = YoutubeDL.getInstance().getInfo(url)
                            val durSec = info.duration
                            val formats = info.formats ?: emptyList()

                            var bestAudioSize = 0L
                            for (f in formats) {
                                val vcodec = f.vcodec ?: "none"
                                val acodec = f.acodec ?: "none"
                                if (vcodec == "none" && acodec != "none") {
                                    val sz = if (f.fileSize > 0) f.fileSize
                                    else if (f.fileSizeApproximate > 0) f.fileSizeApproximate
                                    else ((f.tbr * 1000.0 / 8.0) * durSec).toLong()
                                    if (sz > bestAudioSize) bestAudioSize = sz
                                }
                            }
                            if (bestAudioSize <= 0 && durSec > 0) {
                                bestAudioSize = durSec * 16_000L
                            }

                            val heightMap = linkedMapOf<Int, Long>()
                            for (f in formats) {
                                val h = f.height
                                if (h > 0) {
                                    val vSz = if (f.fileSize > 0) f.fileSize
                                    else if (f.fileSizeApproximate > 0) f.fileSizeApproximate
                                    else ((f.tbr * 1000.0 / 8.0) * durSec).toLong()
                                    val hasAudio = (f.acodec ?: "none") != "none"
                                    val estTotal = if (hasAudio) vSz else (vSz + bestAudioSize)
                                    val prev = heightMap[h] ?: 0L
                                    if (estTotal > prev) heightMap[h] = estTotal
                                }
                            }

                            val videoOptions = heightMap.entries
                                .sortedByDescending { it.key }
                                .filter { it.key in listOf(2160, 1440, 1080, 720, 480, 360, 240) || heightMap.size <= 5 }
                                .map { mapOf("quality" to "${it.key}p", "height" to it.key, "sizeBytes" to it.value) }

                            val audioOptions = listOf(
                                mapOf("quality" to "320kbps", "sizeBytes" to (if (durSec > 0) durSec * 40_000L else bestAudioSize)),
                                mapOf("quality" to "192kbps", "sizeBytes" to (if (durSec > 0) durSec * 24_000L else bestAudioSize)),
                                mapOf("quality" to "128kbps", "sizeBytes" to (if (durSec > 0) durSec * 16_000L else bestAudioSize))
                            )

                            withContext(Dispatchers.Main) {
                                result.success(mapOf(
                                    "ok" to true,
                                    "title" to (info.title ?: "Media"),
                                    "thumbnail" to (info.thumbnail ?: ""),
                                    "uploader" to (info.uploader ?: ""),
                                    "duration" to durSec,
                                    "videoOptions" to videoOptions,
                                    "audioOptions" to audioOptions
                                ))
                            }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                            }
                        }
                    }
                }
                "ytdlpDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: "job"
                    val url = call.argument<String>("url") ?: ""
                    val audioOnly = call.argument<Boolean>("audioOnly") ?: false
                    val quality = call.argument<String>("quality") ?: "best"
                    ioScope.launch {
                        try {
                            ensureYtDlpInit()
                            val workDir = File(cacheDir, "dl_$jobId")
                            if (workDir.exists()) workDir.deleteRecursively()
                            workDir.mkdirs()

                            val request = YoutubeDLRequest(url)
                            request.addOption("-o", "${workDir.absolutePath}/%(title).80s.%(ext)s")
                            request.addOption("--no-mtime")
                            if (audioOnly) {
                                request.addOption("-x")
                                request.addOption("--audio-format", "mp3")
                                val kbps = quality.replace("kbps", "").trim()
                                request.addOption("--audio-quality", if (kbps.isNotEmpty() && kbps.all { it.isDigit() }) "${kbps}K" else "0")
                            } else {
                                val hStr = quality.replace("p", "").trim()
                                if (hStr.isNotEmpty() && hStr.all { it.isDigit() }) {
                                    request.addOption("-f", "bestvideo[height<=$hStr][ext=mp4]+bestaudio[ext=m4a]/best[height<=$hStr]/best")
                                } else {
                                    request.addOption("-f", "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best")
                                }
                                request.addOption("--merge-output-format", "mp4")
                            }

                            YoutubeDL.getInstance().execute(request) { progress, etaInSeconds, line ->
                                runOnUiThread {
                                    methodChannel?.invokeMethod("onYtDlpProgress", mapOf(
                                        "jobId" to jobId,
                                        "progress" to progress.toDouble(),
                                        "eta" to etaInSeconds,
                                        "line" to line
                                    ))
                                }
                            }

                            val outFile = workDir.listFiles()?.filter { it.isFile && it.length() > 0 }?.maxByOrNull { it.length() }
                            if (outFile == null) {
                                withContext(Dispatchers.Main) {
                                    result.success(mapOf("ok" to false, "error" to "No output file produced"))
                                }
                                return@launch
                            }

                            // Copy to Downloads/VoidSingularity via MediaStore (zero MANAGE_EXTERNAL_STORAGE needed!)
                            val mime = if (audioOnly || outFile.extension.equals("mp3", true)) "audio/mpeg" else "video/mp4"
                            val savedDisplay = copyToPublicDownloads(outFile, mime)
                            // Also keep a copy in app filesDir for instant Open/Share from History
                            val histDir = File(filesDir, "downloads")
                            if (!histDir.exists()) histDir.mkdirs()
                            val localCopy = File(histDir, outFile.name)
                            outFile.copyTo(localCopy, overwrite = true)
                            workDir.deleteRecursively()

                            withContext(Dispatchers.Main) {
                                result.success(mapOf(
                                    "ok" to true,
                                    "fileName" to localCopy.name,
                                    "localPath" to localCopy.absolutePath,
                                    "downloadsPath" to savedDisplay,
                                    "sizeBytes" to localCopy.length(),
                                    "mime" to mime
                                ))
                            }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to false, "error" to (e.message ?: e.javaClass.simpleName)))
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun copyToPublicDownloads(src: File, mime: String): String {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, src.name)
                    put(MediaStore.Downloads.MIME_TYPE, mime)
                    put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/VoidSingularity")
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                if (uri != null) {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        src.inputStream().use { it.copyTo(out) }
                    }
                    "Downloads/VoidSingularity/${src.name}"
                } else {
                    src.name
                }
            } else {
                val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS), "VoidSingularity")
                if (!dir.exists()) dir.mkdirs()
                val dest = File(dir, src.name)
                src.copyTo(dest, overwrite = true)
                dest.absolutePath
            }
        } catch (_: Throwable) {
            src.name
        }
    }

    @Synchronized
    private fun ensureYtDlpInit() {
        if (!ytdlpInitialized) {
            YoutubeDL.getInstance().init(applicationContext)
            try { FFmpeg.getInstance().init(applicationContext) } catch (_: Throwable) {}
            ytdlpInitialized = true
        }
    }

    private fun shareFileUri(file: File, mime: String, chooserTitle: String) {
        val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(intent, chooserTitle))
    }
}
