package com.tw1st.void_singularity

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.TextView
import android.widget.Toast
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Transparent floating Quick-Pull Preview Activity!
 * Pops right over YouTube / TikTok / Chrome when sharing a link OR tapping the Floating Void Pull orb,
 * without ever opening the full Void Pull app.
 */
class QuickPullActivity : Activity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var handledClipboard = false
    private var targetUrl: String? = null
    private var platformLabel: String = "Media"

    private lateinit var titleTv: TextView
    private lateinit var nameEdit: EditText
    private lateinit var loader: ProgressBar
    private lateinit var contentBox: LinearLayout
    private lateinit var formatGroup: RadioGroup
    private lateinit var qualityGroup: RadioGroup
    private lateinit var pullBtn: Button

    private var audioOnly = false
    private var selectedQuality = "720p"
    private var videoOpts: List<Map<String, Any>> = emptyList()
    private var audioOpts: List<Map<String, Any>> = emptyList()
    private var thumbnailUrl = ""

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        buildSheetUi()

        if (intent?.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            val shared = intent.getStringExtra(Intent.EXTRA_TEXT)
            val det = VoidPullEngine.extractSupportedUrl(shared)
            if (det != null) {
                targetUrl = det.first
                platformLabel = det.second
                loadPreview(det.first)
            } else {
                Toast.makeText(this, "No supported video link found.", Toast.LENGTH_SHORT).show()
                finish()
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !handledClipboard && intent?.getBooleanExtra("readClipboard", false) == true) {
            handledClipboard = true
            val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val clipText = cm.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()
            val det = VoidPullEngine.extractSupportedUrl(clipText)
            if (det != null) {
                targetUrl = det.first
                platformLabel = det.second
                loadPreview(det.first)
            } else {
                Toast.makeText(this, "Copy a YouTube, TikTok, FB, IG, or Reddit link first!", Toast.LENGTH_SHORT).show()
                finish()
            }
        }
    }

    private fun buildSheetUi() {
        val dp = resources.displayMetrics.density
        val root = FrameLayout(this).apply {
            setOnClickListener { finish() }
        }

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val pad = (18 * dp).toInt()
            setPadding(pad, pad, pad, (22 * dp).toInt())
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF101018"))
                cornerRadii = floatArrayOf(22 * dp, 22 * dp, 22 * dp, 22 * dp, 0f, 0f, 0f, 0f)
                setStroke((1.5f * dp).toInt(), Color.parseColor("#88FF1A2E"))
            }
            setOnClickListener { /* consume */ }
        }

        val header = TextView(this).apply {
            text = "VOID PULL • QUICK PREVIEW"
            setTextColor(Color.parseColor("#FFFF1A2E"))
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            letterSpacing = 0.14f
        }
        card.addView(header)

        titleTv = TextView(this).apply {
            text = "Scanning link..."
            setTextColor(Color.WHITE)
            textSize = 14f
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, (8 * dp).toInt(), 0, (10 * dp).toInt())
        }
        card.addView(titleTv)

        loader = ProgressBar(this).apply {
            isIndeterminate = true
        }
        card.addView(loader)

        contentBox = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            visibility = View.GONE
        }

        val renameLabel = TextView(this).apply {
            text = "FILENAME"
            setTextColor(Color.parseColor("#99FFFFFF"))
            textSize = 10f
            typeface = Typeface.DEFAULT_BOLD
        }
        contentBox.addView(renameLabel)

        nameEdit = EditText(this).apply {
            setTextColor(Color.WHITE)
            setHintTextColor(Color.GRAY)
            textSize = 13f
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FF181826"))
                cornerRadius = 10 * dp
            }
            val p = (10 * dp).toInt()
            setPadding(p, p, p, p)
        }
        contentBox.addView(nameEdit)

        formatGroup = RadioGroup(this).apply {
            orientation = RadioGroup.HORIZONTAL
            setPadding(0, (10 * dp).toInt(), 0, (6 * dp).toInt())
        }
        val rbVid = RadioButton(this).apply {
            text = "VIDEO (MP4)"
            setTextColor(Color.WHITE)
            isChecked = true
            setOnClickListener {
                audioOnly = false
                rebuildQualities()
            }
        }
        val rbAud = RadioButton(this).apply {
            text = "AUDIO (MP3)"
            setTextColor(Color.WHITE)
            setOnClickListener {
                audioOnly = true
                rebuildQualities()
            }
        }
        formatGroup.addView(rbVid)
        formatGroup.addView(rbAud)
        contentBox.addView(formatGroup)

        qualityGroup = RadioGroup(this).apply {
            orientation = RadioGroup.VERTICAL
        }
        contentBox.addView(qualityGroup)

        pullBtn = Button(this).apply {
            text = "PULL IN BACKGROUND"
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#FFFF1A2E"))
                cornerRadius = 12 * dp
            }
            setOnClickListener { startBackgroundPull() }
        }
        val btnLp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, (46 * dp).toInt()).apply {
            topMargin = (14 * dp).toInt()
        }
        contentBox.addView(pullBtn, btnLp)

        card.addView(contentBox)
        root.addView(card, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))
        setContentView(root)
    }

    private fun loadPreview(url: String) {
        scope.launch {
            val res = VoidPullEngine.fetchInfo(applicationContext, url)
            withContext(Dispatchers.Main) {
                loader.visibility = View.GONE
                contentBox.visibility = View.VISIBLE
                if (res["ok"] == true) {
                    val t = (res["title"] as? String) ?: "$platformLabel Media"
                    thumbnailUrl = (res["thumbnail"] as? String) ?: ""
                    titleTv.text = t
                    nameEdit.setText(VoidPullEngine.sanitizeFileName(t))
                    @Suppress("UNCHECKED_CAST")
                    videoOpts = (res["videoOptions"] as? List<Map<String, Any>>) ?: emptyList()
                    @Suppress("UNCHECKED_CAST")
                    audioOpts = (res["audioOptions"] as? List<Map<String, Any>>) ?: emptyList()
                } else {
                    titleTv.text = "$platformLabel Link Ready"
                    nameEdit.setText(VoidPullEngine.sanitizeFileName("${platformLabel}_${System.currentTimeMillis()}"))
                }
                rebuildQualities()
            }
        }
    }

    private fun rebuildQualities() {
        qualityGroup.removeAllViews()
        val list = if (audioOnly) {
            if (audioOpts.isNotEmpty()) audioOpts else listOf(
                mapOf("quality" to "320kbps", "sizeBytes" to 0L),
                mapOf("quality" to "192kbps", "sizeBytes" to 0L),
                mapOf("quality" to "128kbps", "sizeBytes" to 0L)
            )
        } else {
            if (videoOpts.isNotEmpty()) videoOpts else listOf(
                mapOf("quality" to "best", "sizeBytes" to 0L),
                mapOf("quality" to "1080p", "sizeBytes" to 0L),
                mapOf("quality" to "720p", "sizeBytes" to 0L),
                mapOf("quality" to "480p", "sizeBytes" to 0L)
            )
        }
        selectedQuality = (list.first()["quality"] as? String) ?: "best"
        list.take(5).forEachIndexed { idx, opt ->
            val q = (opt["quality"] as? String) ?: "best"
            val sz = (opt["sizeBytes"] as? Number)?.toLong() ?: 0L
            val mb = if (sz > 0) String.format(" • ~%.1f MB", sz / (1024.0 * 1024.0)) else ""
            val rb = RadioButton(this).apply {
                text = "${q.uppercase()}$mb"
                setTextColor(Color.WHITE)
                textSize = 12.5f
                isChecked = idx == 0
                setOnClickListener { selectedQuality = q }
            }
            qualityGroup.addView(rb)
        }
    }

    private fun startBackgroundPull() {
        val url = targetUrl ?: return
        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val sub = prefs.getString("flutter.downloadSubfolder", "Void Pull") ?: "Void Pull"
        val name = nameEdit.text.toString().trim().ifEmpty { "VoidPull_${System.currentTimeMillis()}" }
        val jobId = "qp_${System.currentTimeMillis()}"
        VoidPullDownloadService.enqueue(
            context = applicationContext,
            jobId = jobId,
            url = url,
            customName = name,
            thumbnail = thumbnailUrl,
            audioOnly = audioOnly,
            quality = selectedQuality,
            downloadSubfolder = sub
        )
        Toast.makeText(this, "Pulling $name in background...", Toast.LENGTH_SHORT).show()
        finish()
    }
}
