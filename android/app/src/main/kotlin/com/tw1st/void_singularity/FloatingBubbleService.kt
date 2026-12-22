package com.tw1st.void_singularity

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.hypot

class FloatingBubbleService : Service() {
    companion object {
        const val CHANNEL_ID = "void_pull_bubble"
        const val NOTIF_ID = 4402
        const val AUTO_HIDE_MS = 60_000L // 1 minute of inactivity

        @Volatile var isRunning = false
        @Volatile private var instance: FloatingBubbleService? = null

        // Background pre-fetched metadata cache so QuickPullActivity opens ready to download!
        @Volatile var preloadedUrl: String? = null
        @Volatile var preloadedPlatform: String = "Media"
        @Volatile var preloadedResult: Map<String, Any>? = null
        @Volatile var preloadedDeferred: Deferred<Map<String, Any>>? = null

        fun notifyUserDownloaded() {
            instance?.onUserClickedDownload()
        }

        fun notifyModalDismissedWithoutDownload() {
            instance?.onModalDismissedWithoutDownload()
        }
    }

    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var wm: WindowManager? = null
    private var clipboardManager: ClipboardManager? = null
    private var bubbleView: View? = null
    private var statusDot: View? = null
    private var closeTargetView: View? = null
    private var closeCircleBg: GradientDrawable? = null

    private var lastHandledClipUrl: String? = null
    private var keepBubbleStaying = false

    private val autoHideRunnable = Runnable {
        if (!keepBubbleStaying) {
            hideBubble()
        }
    }

    private val clipListener = ClipboardManager.OnPrimaryClipChangedListener {
        checkClipboardAndTrigger()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            stopSelf()
            return
        }
        instance = this
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        clipboardManager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        startFg()
        clipboardManager?.addPrimaryClipChangedListener(clipListener)
        isRunning = true

        // Bubble stays hidden until a video URL is copied; check once in case user just copied one
        checkClipboardAndTrigger()
    }

    private fun startFg() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Void Pull Smart Link Watcher",
                NotificationManager.IMPORTANCE_MIN
            )
            getSystemService(NotificationManager::class.java)?.createNotificationChannel(ch)
        }
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val n = b.setContentTitle("Void Pull Auto-Bubble Ready")
            .setContentText("Floating orb appears automatically when you copy a video link")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIF_ID, n)
        }
    }

    private fun checkClipboardAndTrigger() {
        try {
            val clip = clipboardManager?.primaryClip
            if (clip == null || clip.itemCount == 0) return
            val text = clip.getItemAt(0)?.coerceToText(this)?.toString() ?: return
            val det = VoidPullEngine.extractSupportedUrl(text) ?: return
            val url = det.first
            val platform = det.second

            // Ignore duplicate callback for the exact same URL if bubble is already visible
            if (url == lastHandledClipUrl && bubbleView != null) {
                resetInactivityTimer()
                return
            }

            lastHandledClipUrl = url
            keepBubbleStaying = false
            startBackgroundPrefetch(url, platform)
            mainHandler.post {
                showBubble()
                setStatusDotColor(Color.parseColor("#FFF59E0B")) // Amber: loading in background
                resetInactivityTimer()
            }
        } catch (_: Throwable) {
            // Clipboard access restricted in background on some OEMs
        }
    }

    private fun startBackgroundPrefetch(url: String, platform: String) {
        preloadedUrl = url
        preloadedPlatform = platform
        preloadedResult = null
        try { preloadedDeferred?.cancel() } catch (_: Throwable) {}

        val job = ioScope.async {
            VoidPullEngine.fetchInfo(applicationContext, url)
        }
        preloadedDeferred = job

        ioScope.launch {
            try {
                val res = job.await()
                if (preloadedUrl == url) {
                    preloadedResult = res
                    mainHandler.post {
                        // Green dot: video info is ALREADY loaded & ready to download!
                        setStatusDotColor(Color.parseColor("#FF22C55E"))
                    }
                }
            } catch (_: Throwable) {
                // QuickPullActivity will gracefully fallback if cancelled or failed
            }
        }
    }

    private fun setStatusDotColor(color: Int) {
        val dot = statusDot ?: return
        val bg = dot.background as? GradientDrawable ?: return
        bg.setColor(color)
    }

    private fun resetInactivityTimer() {
        mainHandler.removeCallbacks(autoHideRunnable)
        if (!keepBubbleStaying) {
            mainHandler.postDelayed(autoHideRunnable, AUTO_HIDE_MS)
        }
    }

    private fun cancelInactivityTimer() {
        mainHandler.removeCallbacks(autoHideRunnable)
    }

    private fun onUserClickedDownload() {
        // User clicked to download — bubble stays until dragged to close!
        keepBubbleStaying = true
        cancelInactivityTimer()
    }

    private fun onModalDismissedWithoutDownload() {
        if (!keepBubbleStaying && bubbleView != null) {
            resetInactivityTimer()
        }
    }

    private fun showBubble() {
        if (bubbleView != null) return
        val windowManager = wm ?: return
        val dp = resources.displayMetrics.density
        val sz = (56 * dp).toInt()

        val container = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#EB0A0A10"))
                setStroke((2.2f * dp).toInt(), Color.parseColor("#FFFF1A2E"))
            }
            elevation = 10f * dp
        }

        val icon = ImageView(this).apply {
            setImageResource(R.mipmap.ic_launcher)
            val pad = (9 * dp).toInt()
            setPadding(pad, pad, pad, pad)
        }
        container.addView(icon, FrameLayout.LayoutParams(sz, sz))

        // Ready / Loading status dot on top-right corner of the bubble
        val dotSize = (12 * dp).toInt()
        val dot = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.parseColor("#FFF59E0B"))
                setStroke((1.5f * dp).toInt(), Color.parseColor("#FF0A0A10"))
            }
        }
        val dotLp = FrameLayout.LayoutParams(dotSize, dotSize, Gravity.TOP or Gravity.END).apply {
            topMargin = (2 * dp).toInt()
            marginEnd = (2 * dp).toInt()
        }
        container.addView(dot, dotLp)
        statusDot = dot

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val lp = WindowManager.LayoutParams(
            sz,
            sz,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = (12 * dp).toInt()
            y = (220 * dp).toInt()
        }

        val screenW = resources.displayMetrics.widthPixels
        val screenH = resources.displayMetrics.heightPixels

        var startX = 0
        var startY = 0
        var touchX = 0f
        var touchY = 0f
        var moved = false
        var overCloseZone = false

        container.setOnTouchListener { _, ev ->
            when (ev.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = lp.x
                    startY = lp.y
                    touchX = ev.rawX
                    touchY = ev.rawY
                    moved = false
                    overCloseZone = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (touchX - ev.rawX).toInt()
                    val dy = (ev.rawY - touchY).toInt()
                    if (abs(dx) > 10 || abs(dy) > 10) {
                        if (!moved) {
                            moved = true
                            showCloseTarget()
                        }
                    }
                    lp.x = startX + dx
                    lp.y = startY + dy
                    try { windowManager.updateViewLayout(container, lp) } catch (_: Throwable) {}

                    if (moved) {
                        val targetCx = screenW * 0.5f
                        val targetCy = screenH - (76 * dp)
                        val dist = hypot((ev.rawX - targetCx).toDouble(), (ev.rawY - targetCy).toDouble())
                        val nowOver = dist < (68 * dp)
                        if (nowOver != overCloseZone) {
                            overCloseZone = nowOver
                            updateCloseTargetHighlight(nowOver)
                        }
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    hideCloseTarget()
                    if (moved && overCloseZone) {
                        // Dragged to close target -> dismiss bubble!
                        keepBubbleStaying = false
                        hideBubble()
                    } else if (!moved) {
                        // User tapped bubble -> pause auto-hide while modal is open
                        cancelInactivityTimer()
                        val quick = Intent(this, QuickPullActivity::class.java).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            putExtra("readClipboard", true)
                            if (preloadedUrl != null) {
                                putExtra("preloadedUrl", preloadedUrl)
                                putExtra("preloadedPlatform", preloadedPlatform)
                            }
                        }
                        startActivity(quick)
                    } else {
                        // User just repositioned bubble -> refresh inactivity timer if not staying
                        resetInactivityTimer()
                    }
                    true
                }
                else -> false
            }
        }

        bubbleView = container
        try {
            windowManager.addView(container, lp)
        } catch (_: Throwable) {
            bubbleView = null
        }
    }

    private fun showCloseTarget() {
        if (closeTargetView != null) return
        val windowManager = wm ?: return
        val dp = resources.displayMetrics.density
        val sz = (58 * dp).toInt()

        val bg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#CC14141F"))
            setStroke((2f * dp).toInt(), Color.parseColor("#FFFF1A2E"))
        }
        closeCircleBg = bg

        val target = FrameLayout(this).apply {
            background = bg
            elevation = 8f * dp
        }
        val xTv = TextView(this).apply {
            text = "✕"
            setTextColor(Color.WHITE)
            textSize = 20f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        target.addView(xTv, FrameLayout.LayoutParams(sz, sz, Gravity.CENTER))

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }

        val lp = WindowManager.LayoutParams(
            sz,
            sz,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = (46 * dp).toInt()
        }

        closeTargetView = target
        try {
            windowManager.addView(target, lp)
        } catch (_: Throwable) {
            closeTargetView = null
        }
    }

    private fun updateCloseTargetHighlight(active: Boolean) {
        closeCircleBg?.setColor(
            if (active) Color.parseColor("#EEFF1A2E") else Color.parseColor("#CC14141F")
        )
        closeTargetView?.scaleX = if (active) 1.18f else 1.0f
        closeTargetView?.scaleY = if (active) 1.18f else 1.0f
    }

    private fun hideCloseTarget() {
        try {
            if (closeTargetView != null) wm?.removeView(closeTargetView)
        } catch (_: Throwable) {}
        closeTargetView = null
        closeCircleBg = null
    }

    private fun hideBubble() {
        cancelInactivityTimer()
        hideCloseTarget()
        try {
            if (bubbleView != null) wm?.removeView(bubbleView)
        } catch (_: Throwable) {}
        bubbleView = null
        statusDot = null
    }

    override fun onDestroy() {
        isRunning = false
        instance = null
        try { clipboardManager?.removePrimaryClipChangedListener(clipListener) } catch (_: Throwable) {}
        hideBubble()
        ioScope.cancel()
        super.onDestroy()
    }
}
