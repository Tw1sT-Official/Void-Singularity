package com.tw1st.void_singularity

import android.content.Context
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object VoidPullEngine {
    @Volatile var initialized = false
    private val logsLock = Any()
    private val techLogs = ArrayDeque<String>(120)

    fun log(msg: String) {
        val ts = SimpleDateFormat("HH:mm:ss", Locale.US).format(Date())
        synchronized(logsLock) {
            if (techLogs.size >= 120) techLogs.removeFirst()
            techLogs.addLast("[$ts] $msg")
        }
    }

    fun getLogsText(): String = synchronized(logsLock) {
        if (techLogs.isEmpty()) "No technical logs recorded yet." else techLogs.joinToString("\n")
    }

    fun clearLogs() = synchronized(logsLock) { techLogs.clear() }

    @Synchronized
    fun ensureInit(context: Context) {
        if (!initialized) {
            val appCtx = context.applicationContext
            YoutubeDL.getInstance().init(appCtx)
            try { FFmpeg.getInstance().init(appCtx) } catch (e: Throwable) {
                log("FFmpeg init warning: ${e.message}")
            }
            initialized = true
            log("Engine initialized (${try { YoutubeDL.getInstance().version(appCtx) } catch (_: Throwable) { "bundled" }})")
        }
    }

    fun updateEngine(context: Context): Map<String, Any> {
        return try {
            ensureInit(context)
            val status = YoutubeDL.getInstance().updateYoutubeDL(context.applicationContext, YoutubeDL.UpdateChannel._STABLE)
            val ver = try { YoutubeDL.getInstance().version(context.applicationContext) } catch (_: Throwable) { "latest" }
            log("Engine update: ${status?.name ?: "DONE"} ($ver)")
            mapOf("ok" to true, "status" to (status?.name ?: "DONE"), "version" to (ver ?: "latest"))
        } catch (e: Throwable) {
            log("Engine update failed: ${e.message ?: e.javaClass.simpleName}")
            mapOf("ok" to false, "error" to humanizeError(e.message ?: e.javaClass.simpleName))
        }
    }

    fun fetchInfo(context: Context, url: String): Map<String, Any> {
        return try {
            ensureInit(context)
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

            mapOf(
                "ok" to true,
                "title" to (info.title ?: "Media"),
                "thumbnail" to (info.thumbnail ?: ""),
                "uploader" to (info.uploader ?: ""),
                "duration" to durSec,
                "videoOptions" to videoOptions,
                "audioOptions" to audioOptions
            )
        } catch (e: Throwable) {
            val raw = e.message ?: e.javaClass.simpleName
            log("FetchInfo error ($url): $raw")
            mapOf("ok" to false, "error" to humanizeError(raw), "rawError" to raw)
        }
    }

    fun looksOutdatedExtractor(raw: String): Boolean {
        val l = raw.lowercase(Locale.US)
        return l.contains("403") || l.contains("forbidden") || l.contains("unable to extract") ||
            l.contains("signature") || l.contains("nsig") || l.contains("player response") ||
            l.contains("unsupported url") || l.contains("extractor")
    }

    fun humanizeError(raw: String): String {
        val l = raw.lowercase(Locale.US)
        return when {
            l.contains("video unavailable") || l.contains("not available") || l.contains("404") || l.contains("does not exist") ->
                "Video not found or unavailable."
            l.contains("private video") || l.contains("members-only") || l.contains("login required") || l.contains("sign in") ->
                "Video is private or requires login."
            l.contains("age") && l.contains("restrict") ->
                "Video is age-restricted."
            l.contains("unable to resolve host") || l.contains("network is unreachable") || l.contains("timed out") || l.contains("connection reset") || l.contains("failed to establish") ->
                "No internet connection or connection interrupted."
            l.contains("403") || l.contains("forbidden") || l.contains("unable to extract") || l.contains("signature") ->
                "Site blocked request or engine needs update."
            l.contains("unsupported url") ->
                "This link or website is not supported."
            l.contains("no space left") ->
                "Not enough storage space on device."
            l.contains("copyright") || l.contains("removed") ->
                "Video was removed or blocked."
            else -> "Download failed. Check Technical Logs in Settings for details."
        }
    }

    fun extractSupportedUrl(raw: String?): Pair<String, String>? {
        if (raw.isNullOrBlank()) return null
        val m = Regex("https?://[^\\s<>\"]+", RegexOption.IGNORE_CASE).find(raw) ?: return null
        val url = m.value.replace(Regex("[),.;!?]+$"), "")
        val host = try { java.net.URI(url).host?.lowercase(Locale.US)?.removePrefix("www.") ?: "" } catch (_: Throwable) { "" }
        val hosts = mapOf(
            "youtube.com" to "YouTube", "youtu.be" to "YouTube", "music.youtube.com" to "YouTube Music",
            "tiktok.com" to "TikTok", "vm.tiktok.com" to "TikTok", "vt.tiktok.com" to "TikTok",
            "facebook.com" to "Facebook", "fb.watch" to "Facebook", "m.facebook.com" to "Facebook",
            "instagram.com" to "Instagram", "instagr.am" to "Instagram",
            "x.com" to "X / Twitter", "twitter.com" to "X / Twitter",
            "reddit.com" to "Reddit", "redd.it" to "Reddit",
            "soundcloud.com" to "SoundCloud", "vimeo.com" to "Vimeo",
            "twitch.tv" to "Twitch", "clips.twitch.tv" to "Twitch",
            "dailymotion.com" to "Dailymotion", "bilibili.com" to "Bilibili", "b23.tv" to "Bilibili",
            "pinterest.com" to "Pinterest", "pin.it" to "Pinterest", "rumble.com" to "Rumble", "streamable.com" to "Streamable"
        )
        for ((k, v) in hosts) {
            if (host == k || host.endsWith(".$k")) return url to v
        }
        return null
    }

    private val sizeRegex = Regex("""of\s+~?\s*([0-9]+(?:\.[0-9]+)?)\s*(KiB|MiB|GiB|KB|MB|GB|B)""", RegexOption.IGNORE_CASE)

    fun parseTotalMb(line: String): Double {
        val m = sizeRegex.find(line) ?: return 0.0
        val num = m.groupValues[1].toDoubleOrNull() ?: return 0.0
        return when (m.groupValues[2].lowercase(Locale.US)) {
            "gib", "gb" -> num * 1024.0
            "mib", "mb" -> num
            "kib", "kb" -> num / 1024.0
            else -> num / (1024.0 * 1024.0)
        }
    }

    fun sanitizeFileName(name: String): String {
        val cleaned = name.replace(Regex("[\\\\/:*?\"<>|\\r\\n]"), "_").trim()
        return if (cleaned.isEmpty()) "VoidPull_${System.currentTimeMillis()}" else cleaned.take(90)
    }
}
