package com.tw1st.void_singularity

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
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
    private var introPlayer: MediaPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        VoidPullDownloadService.onTaskUpdate = { map ->
            runOnUiThread { channel.invokeMethod("onTaskUpdate", map) }
        }
        VoidPullDownloadService.onTaskCompleted = { map ->
            runOnUiThread { channel.invokeMethod("onTaskCompleted", map) }
        }

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "playIntroAudio" -> {
                    try {
                        introPlayer?.release()
                        introPlayer = MediaPlayer.create(this, R.raw.twist_intro)?.apply {
                            setOnCompletionListener { it.release() }
                            start()
                        }
                        result.success(true)
                    } catch (_: Throwable) {
                        result.success(false)
                    }
                }
                "stopIntroAudio" -> {
                    try {
                        introPlayer?.stop()
                        introPlayer?.release()
                        introPlayer = null
                    } catch (_: Throwable) {}
                    result.success(true)
                }
                "ytdlpInit" -> {
                    ioScope.launch {
                        try {
                            VoidPullEngine.ensureInit(applicationContext)
                            val ver = try {
                                com.yausername.youtubedl_android.YoutubeDL.getInstance().version(applicationContext)
                            } catch (_: Throwable) { "bundled" }
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to true, "version" to (ver ?: "ready")))
                            }
                        } catch (e: Throwable) {
                            withContext(Dispatchers.Main) {
                                result.success(mapOf("ok" to false, "error" to VoidPullEngine.humanizeError(e.message ?: "")))
                            }
                        }
                    }
                }
                "ytdlpUpdate" -> {
                    ioScope.launch {
                        val res = VoidPullEngine.updateEngine(applicationContext)
                        withContext(Dispatchers.Main) { result.success(res) }
                    }
                }
                "ytdlpFetchInfo" -> {
                    val url = call.argument<String>("url") ?: ""
                    ioScope.launch {
                        val res = VoidPullEngine.fetchInfo(applicationContext, url)
                        withContext(Dispatchers.Main) { result.success(res) }
                    }
                }
                "enqueueBgDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: "job_${System.currentTimeMillis()}"
                    val url = call.argument<String>("url") ?: ""
                    val customName = call.argument<String>("customName") ?: "Media"
                    val thumbnail = call.argument<String>("thumbnail") ?: ""
                    val audioOnly = call.argument<Boolean>("audioOnly") ?: false
                    val quality = call.argument<String>("quality") ?: "best"
                    val subfolder = call.argument<String>("downloadSubfolder") ?: "Void Pull"
                    VoidPullDownloadService.enqueue(applicationContext, jobId, url, customName, thumbnail, audioOnly, quality, subfolder)
                    result.success(true)
                }
                "pauseDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: ""
                    VoidPullDownloadService.pause(applicationContext, jobId)
                    result.success(true)
                }
                "resumeDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: ""
                    VoidPullDownloadService.resume(applicationContext, jobId)
                    result.success(true)
                }
                "removeDownload" -> {
                    val jobId = call.argument<String>("jobId") ?: ""
                    VoidPullDownloadService.remove(jobId)
                    result.success(true)
                }
                "clearFinishedDownloads" -> {
                    VoidPullDownloadService.clearDone()
                    result.success(true)
                }
                "getActiveTasks" -> {
                    result.success(VoidPullDownloadService.tasks.map { it.toMap() })
                }
                "getTechLogs" -> result.success(VoidPullEngine.getLogsText())
                "clearTechLogs" -> {
                    VoidPullEngine.clearLogs()
                    result.success(true)
                }
                "renameLocalFile" -> {
                    try {
                        val oldPath = call.argument<String>("oldPath") ?: ""
                        val newBase = VoidPullEngine.sanitizeFileName(call.argument<String>("newName") ?: "")
                        val src = File(oldPath)
                        if (src.exists() && newBase.isNotEmpty()) {
                            val ext = src.extension
                            val dest = File(src.parentFile, if (ext.isNotEmpty()) "$newBase.$ext" else newBase)
                            if (src.renameTo(dest)) {
                                result.success(mapOf("ok" to true, "newPath" to dest.absolutePath, "newFileName" to dest.name))
                            } else {
                                result.success(mapOf("ok" to false))
                            }
                        } else {
                            result.success(mapOf("ok" to false))
                        }
                    } catch (_: Throwable) {
                        result.success(mapOf("ok" to false))
                    }
                }
                "setFloatingBubble" -> {
                    val enable = call.argument<Boolean>("enable") ?: false
                    if (enable) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
                            result.success(false)
                        } else {
                            val intent = Intent(this, FloatingBubbleService::class.java)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent) else startService(intent)
                            result.success(true)
                        }
                    } else {
                        stopService(Intent(this, FloatingBubbleService::class.java))
                        result.success(true)
                    }
                }
                "getPermissionStatuses" -> {
                    val notifOk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    } else true
                    val overlayOk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) Settings.canDrawOverlays(this) else true
                    val batteryOk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(packageName) == true
                    } else true
                    result.success(mapOf(
                        "notifications" to notifOk,
                        "overlay" to overlayOk,
                        "battery" to batteryOk,
                        "bubbleRunning" to FloatingBubbleService.isRunning
                    ))
                }
                "requestNotificationPerm" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.POST_NOTIFICATIONS), 901)
                    }
                    result.success(true)
                }
                "requestOverlayPerm" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    }
                    result.success(true)
                }
                "requestBatteryOpt" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
                        } catch (_: Throwable) {
                            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                        }
                    }
                    result.success(true)
                }
                "shareAppApk" -> {
                    ioScope.launch {
                        try {
                            val src = File(applicationInfo.sourceDir)
                            val out = File(cacheDir, "VoidPull_v0.2.apk")
                            src.copyTo(out, overwrite = true)
                            withContext(Dispatchers.Main) {
                                shareFileUri(out, "application/vnd.android.package-archive", "Share Void Pull APK")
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
                        } else result.success(false)
                    } catch (_: Throwable) { result.success(false) }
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
                        } else result.success(false)
                    } catch (_: Throwable) { result.success(false) }
                }
                "openAppSettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                        result.success(true)
                    } catch (_: Throwable) { result.success(false) }
                }
                else -> result.notImplemented()
            }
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

    override fun onDestroy() {
        try { introPlayer?.release() } catch (_: Throwable) {}
        super.onDestroy()
    }
}
