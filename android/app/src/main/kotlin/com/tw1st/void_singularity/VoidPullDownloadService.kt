package com.tw1st.void_singularity

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Environment
import android.os.IBinder
import android.os.PowerManager
import android.provider.MediaStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.CopyOnWriteArrayList

data class BgDownloadTask(
    val jobId: String,
    val url: String,
    val customName: String,
    val thumbnail: String,
    val audioOnly: Boolean,
    val quality: String,
    val downloadSubfolder: String,
    @Volatile var status: String = "queued", // queued | downloading | paused | completed | failed
    @Volatile var progress: Double = 0.0,
    @Volatile var downloadedMb: Double = 0.0,
    @Volatile var totalMb: Double = 0.0,
    @Volatile var errorText: String = "",
    @Volatile var retries: Int = 0,
    @Volatile var fileName: String = "",
    @Volatile var localPath: String = "",
    @Volatile var downloadsPath: String = "",
    @Volatile var sizeBytes: Long = 0L,
    @Volatile var mime: String = "video/mp4"
) {
    fun toMap(): Map<String, Any> = mapOf(
        "jobId" to jobId,
        "url" to url,
        "title" to customName,
        "thumbnail" to thumbnail,
        "audioOnly" to audioOnly,
        "quality" to quality,
        "status" to status,
        "progress" to progress,
        "downloadedMb" to downloadedMb,
        "totalMb" to totalMb,
        "errorText" to errorText,
        "retries" to retries,
        "fileName" to fileName,
        "localPath" to localPath,
        "downloadsPath" to downloadsPath,
        "sizeBytes" to sizeBytes,
        "mime" to mime
    )
}

class VoidPullDownloadService : Service() {
    companion object {
        const val CHANNEL_ID = "void_pull_downloads"
        const val NOTIF_ID = 4401
        const val ACTION_ENQUEUE = "com.tw1st.void_pull.ENQUEUE"
        const val ACTION_PAUSE = "com.tw1st.void_pull.PAUSE"
        const val ACTION_RESUME = "com.tw1st.void_pull.RESUME"
        const val ACTION_REMOVE = "com.tw1st.void_pull.REMOVE"
        const val ACTION_CLEAR_DONE = "com.tw1st.void_pull.CLEAR_DONE"

        val tasks = CopyOnWriteArrayList<BgDownloadTask>()
        private val pausedIds = ConcurrentHashMap.newKeySet<String>()
        private val cancelledIds = ConcurrentHashMap.newKeySet<String>()
        @Volatile var onTaskUpdate: ((Map<String, Any>) -> Unit)? = null
        @Volatile var onTaskCompleted: ((Map<String, Any>) -> Unit)? = null

        fun enqueue(
            context: Context,
            jobId: String,
            url: String,
            customName: String,
            thumbnail: String,
            audioOnly: Boolean,
            quality: String,
            downloadSubfolder: String
        ) {
            val intent = Intent(context, VoidPullDownloadService::class.java).apply {
                action = ACTION_ENQUEUE
                putExtra("jobId", jobId)
                putExtra("url", url)
                putExtra("customName", customName)
                putExtra("thumbnail", thumbnail)
                putExtra("audioOnly", audioOnly)
                putExtra("quality", quality)
                putExtra("downloadSubfolder", downloadSubfolder)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun pause(context: Context, jobId: String) {
            pausedIds.add(jobId)
            try { com.yausername.youtubedl_android.YoutubeDL.getInstance().destroyProcessById(jobId) } catch (_: Throwable) {}
            tasks.firstOrNull { it.jobId == jobId }?.let {
                it.status = "paused"
                onTaskUpdate?.invoke(it.toMap())
            }
        }

        fun resume(context: Context, jobId: String) {
            pausedIds.remove(jobId)
            cancelledIds.remove(jobId)
            val t = tasks.firstOrNull { it.jobId == jobId } ?: return
            t.status = "queued"
            t.errorText = ""
            onTaskUpdate?.invoke(t.toMap())
            val intent = Intent(context, VoidPullDownloadService::class.java).apply {
                action = ACTION_RESUME
                putExtra("jobId", jobId)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun remove(jobId: String) {
            cancelledIds.add(jobId)
            pausedIds.remove(jobId)
            try { com.yausername.youtubedl_android.YoutubeDL.getInstance().destroyProcessById(jobId) } catch (_: Throwable) {}
            tasks.removeAll { it.jobId == jobId }
        }

        fun clearDone() {
            tasks.removeAll { it.status == "completed" || it.status == "failed" }
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    @Volatile private var workerRunning = false
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startFgNotification("Void Pull", "Preparing background download...", 0, true)

        when (intent?.action) {
            ACTION_ENQUEUE -> {
                val jobId = intent.getStringExtra("jobId") ?: "job_${System.currentTimeMillis()}"
                val url = intent.getStringExtra("url") ?: ""
                val customName = VoidPullEngine.sanitizeFileName(intent.getStringExtra("customName") ?: "Media")
                val thumbnail = intent.getStringExtra("thumbnail") ?: ""
                val audioOnly = intent.getBooleanExtra("audioOnly", false)
                val quality = intent.getStringExtra("quality") ?: "best"
                val subfolder = intent.getStringExtra("downloadSubfolder") ?: "Void Pull"
                val task = BgDownloadTask(
                    jobId = jobId,
                    url = url,
                    customName = customName,
                    thumbnail = thumbnail,
                    audioOnly = audioOnly,
                    quality = quality,
                    downloadSubfolder = subfolder
                )
                tasks.add(0, task)
                onTaskUpdate?.invoke(task.toMap())
            }
            ACTION_RESUME -> {
                // Already marked queued in companion
            }
        }

        kickWorker()
        return START_STICKY
    }

    private fun kickWorker() {
        if (workerRunning) return
        workerRunning = true
        acquireWakeLock()
        scope.launch {
            try {
                while (true) {
                    val next = tasks.lastOrNull { it.status == "queued" } ?: break
                    runTaskWithAutoRetry(next)
                }
            } finally {
                workerRunning = false
                releaseWakeLock()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
    }

    private suspend fun runTaskWithAutoRetry(task: BgDownloadTask) {
        val maxAttempts = 3
        var updatedEngineOnce = false
        while (task.retries < maxAttempts) {
            if (pausedIds.contains(task.jobId) || cancelledIds.contains(task.jobId)) {
                if (pausedIds.contains(task.jobId)) {
                    task.status = "paused"
                    onTaskUpdate?.invoke(task.toMap())
                }
                return
            }

            task.status = "downloading"
            task.errorText = ""
            onTaskUpdate?.invoke(task.toMap())
            updateNotif(task.customName, "Starting download...", (task.progress * 100).toInt(), task.progress <= 0)

            try {
                VoidPullEngine.ensureInit(applicationContext)
                val workDir = File(cacheDir, "vp_${task.jobId}")
                if (!workDir.exists()) workDir.mkdirs()

                val safeBase = VoidPullEngine.sanitizeFileName(task.customName)
                val req = com.yausername.youtubedl_android.YoutubeDLRequest(task.url)
                req.addOption("-o", "${workDir.absolutePath}/$safeBase.%(ext)s")
                req.addOption("--continue") // Enables Pause/Resume & Auto-Retry without restarting from 0!
                req.addOption("--no-mtime")
                req.addOption("--retries", "3")
                req.addOption("--fragment-retries", "3")
                if (task.audioOnly) {
                    req.addOption("-x")
                    req.addOption("--audio-format", "mp3")
                    val kbps = task.quality.replace("kbps", "").trim()
                    req.addOption("--audio-quality", if (kbps.isNotEmpty() && kbps.all { it.isDigit() }) "${kbps}K" else "0")
                } else {
                    val hStr = task.quality.replace("p", "").trim()
                    if (hStr.isNotEmpty() && hStr.all { it.isDigit() }) {
                        req.addOption("-f", "bestvideo[height<=$hStr][ext=mp4]+bestaudio[ext=m4a]/best[height<=$hStr]/best")
                    } else {
                        req.addOption("-f", "bestvideo[ext=mp4]+bestaudio[ext=m4a]/best[ext=mp4]/best")
                    }
                    req.addOption("--merge-output-format", "mp4")
                }

                com.yausername.youtubedl_android.YoutubeDL.getInstance().execute(req, task.jobId) { prog, _, line ->
                    if (prog >= 0) {
                        task.progress = (prog / 100.0).coerceIn(0.0, 1.0)
                    }
                    val parsedTotal = VoidPullEngine.parseTotalMb(line)
                    if (parsedTotal > 0.0) {
                        task.totalMb = parsedTotal
                    }
                    if (task.totalMb > 0.0) {
                        task.downloadedMb = task.totalMb * task.progress
                    }
                    onTaskUpdate?.invoke(task.toMap())
                    val pct = (task.progress * 100).toInt()
                    val mbStr = if (task.totalMb > 0) String.format("%.1f MB / %.1f MB (%d%%)", task.downloadedMb, task.totalMb, pct) else "$pct%"
                    updateNotif(task.customName, mbStr, pct, false)
                }

                if (pausedIds.contains(task.jobId) || cancelledIds.contains(task.jobId)) {
                    if (pausedIds.contains(task.jobId)) {
                        task.status = "paused"
                        onTaskUpdate?.invoke(task.toMap())
                    }
                    return
                }

                val outFile = workDir.listFiles()?.filter { it.isFile && it.length() > 0 && !it.name.endsWith(".part") }?.maxByOrNull { it.length() }
                    ?: throw IllegalStateException("No output file produced")

                val mime = if (task.audioOnly || outFile.extension.equals("mp3", true)) "audio/mpeg" else "video/mp4"
                val dlDisplay = saveToConfiguredFolder(outFile, mime, task.downloadSubfolder)

                val histDir = File(filesDir, "downloads")
                if (!histDir.exists()) histDir.mkdirs()
                val localCopy = File(histDir, outFile.name)
                outFile.copyTo(localCopy, overwrite = true)
                workDir.deleteRecursively()

                val mb = localCopy.length() / (1024.0 * 1024.0)
                task.status = "completed"
                task.progress = 1.0
                task.totalMb = mb
                task.downloadedMb = mb
                task.fileName = localCopy.name
                task.localPath = localCopy.absolutePath
                task.downloadsPath = dlDisplay
                task.sizeBytes = localCopy.length()
                task.mime = mime
                task.errorText = ""
                VoidPullEngine.log("Completed: ${localCopy.name} (${String.format("%.1f", mb)} MB)")
                onTaskUpdate?.invoke(task.toMap())
                onTaskCompleted?.invoke(task.toMap())
                return
            } catch (e: Throwable) {
                if (pausedIds.contains(task.jobId)) {
                    task.status = "paused"
                    onTaskUpdate?.invoke(task.toMap())
                    return
                }
                if (cancelledIds.contains(task.jobId)) return

                val raw = e.message ?: e.javaClass.simpleName
                VoidPullEngine.log("Download attempt ${task.retries + 1} failed (${task.customName}): $raw")
                task.retries++

                // If error looks like outdated yt-dlp extractor, auto-update engine once before retrying!
                if (!updatedEngineOnce && VoidPullEngine.looksOutdatedExtractor(raw)) {
                    updatedEngineOnce = true
                    VoidPullEngine.log("Outdated extractor detected — auto-updating yt-dlp before retry...")
                    VoidPullEngine.updateEngine(applicationContext)
                }

                if (task.retries < maxAttempts) {
                    delay(1800L)
                } else {
                    task.status = "failed"
                    task.errorText = VoidPullEngine.humanizeError(raw)
                    onTaskUpdate?.invoke(task.toMap())
                    return
                }
            }
        }
    }

    private fun saveToConfiguredFolder(src: File, mime: String, subfolder: String): String {
        val cleanSub = subfolder.trim().trim('/')
        val relPath = if (cleanSub.isEmpty()) Environment.DIRECTORY_DOWNLOADS else "${Environment.DIRECTORY_DOWNLOADS}/$cleanSub"
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, src.name)
                    put(MediaStore.Downloads.MIME_TYPE, mime)
                    put(MediaStore.Downloads.RELATIVE_PATH, relPath)
                }
                val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                if (uri != null) {
                    contentResolver.openOutputStream(uri)?.use { out -> src.inputStream().use { it.copyTo(out) } }
                    "$relPath/${src.name}"
                } else src.name
            } else {
                val base = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                val dir = if (cleanSub.isEmpty()) base else File(base, cleanSub)
                if (!dir.exists()) dir.mkdirs()
                val dest = File(dir, src.name)
                src.copyTo(dest, overwrite = true)
                dest.absolutePath
            }
        } catch (e: Throwable) {
            VoidPullEngine.log("MediaStore save fallback: ${e.message}")
            src.name
        }
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(CHANNEL_ID, "Void Pull Downloads", NotificationManager.IMPORTANCE_LOW)
            val nm = getSystemService(NotificationManager::class.java)
            nm?.createNotificationChannel(ch)
        }
    }

    private fun buildNotif(title: String, text: String, progress: Int, indeterminate: Boolean): Notification {
        val openIntent = Intent(this, MainActivity::class.java)
        val pi = PendingIntent.getActivity(this, 0, openIntent, PendingIntent.FLAG_IMMUTABLE)
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        return b.setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(pi)
            .setOngoing(true)
            .setProgress(100, progress.coerceIn(0, 100), indeterminate)
            .build()
    }

    private fun startFgNotification(title: String, text: String, progress: Int, indeterminate: Boolean) {
        val n = buildNotif(title, text, progress, indeterminate)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    private fun updateNotif(title: String, text: String, progress: Int, indeterminate: Boolean) {
        val nm = getSystemService(NotificationManager::class.java)
        nm?.notify(NOTIF_ID, buildNotif(title, text, progress, indeterminate))
    }

    private fun acquireWakeLock() {
        try {
            val pm = getSystemService(PowerManager::class.java)
            wakeLock = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "VoidPull::DownloadLock")?.apply {
                acquire(30 * 60 * 1000L)
            }
        } catch (_: Throwable) {}
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Throwable) {}
        wakeLock = null
    }
}
