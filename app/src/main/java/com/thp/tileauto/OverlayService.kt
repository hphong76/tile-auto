package com.thp.tileauto

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.abs

class OverlayService : Service() {

    private lateinit var wm: WindowManager
    private lateinit var cfg: ConfigStore
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null

    private var screenW = 1080
    private var screenH = 2400
    private var screenDpi = 420

    private val frameLock = Any()
    private var latestBitmap: Bitmap? = null
    private var lastFrameTick = 0L
    @Volatile private var frameSeq = 0L
    @Volatile private var urgentCapture = false

    private val settledLock = Any()
    private var settledHudBitmap: Bitmap? = null

    private var barView: View? = null
    private var barParams: WindowManager.LayoutParams? = null
    private var hudView: TileHudView? = null
    private var calibOverlay: View? = null
    private var headerText: TextView? = null
    private var statusText: TextView? = null
    private var btnAuto: Button? = null
    private var btnAutoSoi: Button? = null
    private var btnHud: Button? = null

    @Volatile private var autoRunning = false
    @Volatile private var autoSoiRunning = false
    @Volatile private var busyWorker = false

    // Blacklist thẻ không phản hồi có tự hết hạn sau 5 giây + nhớ thẻ vừa bấm để phát hiện kẹt ngay lượt sau (không cần quét kép!)
    private val failedTapsUntil = HashMap<Pair<Int, Int>, Long>()
    private var lastTappedKey: Pair<Int, Int>? = null
    private var lastBoardCount = -1
    private var lastTrayCount = -1
    private var emptyBoardTicks = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        cfg = ConfigStore(this)

        startForegroundNotif()
        initScreenMetrics()

        val resultCode = intent?.getIntExtra("resultCode", Activity.RESULT_CANCELED) ?: Activity.RESULT_CANCELED
        @Suppress("DEPRECATION")
        val data = intent?.getParcelableExtra<Intent>("data")

        if (resultCode == Activity.RESULT_OK && data != null) {
            setupMediaProjection(resultCode, data)
            showHudOverlay()
            showControlBar()
            updateHeaderText()
        } else {
            Toast.makeText(this, "Chưa cấp quyền ghi màn hình!", Toast.LENGTH_SHORT).show()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startForegroundNotif() {
        val chId = "tileauto_ch"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(chId, "TileAuto v100 Service", NotificationManager.IMPORTANCE_LOW)
        )
        val notif = Notification.Builder(this, chId)
            .setContentTitle("TileAuto v100 • Superhuman Turbo AI")
            .setContentText("Lookahead 15 nước + Bắn liên thanh bộ 3 + X-Ray")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(404, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(404, notif)
        }
    }

    private fun initScreenMetrics() {
        screenDpi = resources.displayMetrics.densityDpi
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val b = wm.currentWindowMetrics.bounds
            screenW = b.width()
            screenH = b.height()
        } else {
            val dm = DisplayMetrics()
            @Suppress("DEPRECATION")
            wm.defaultDisplay.getRealMetrics(dm)
            screenW = dm.widthPixels
            screenH = dm.heightPixels
        }
    }

    private fun releaseMediaProjection() {
        try { virtualDisplay?.release() } catch (_: Exception) {}
        virtualDisplay = null
        try { imageReader?.close() } catch (_: Exception) {}
        imageReader = null
        try { mediaProjection?.stop() } catch (_: Exception) {}
        mediaProjection = null
        try { captureThread?.quitSafely() } catch (_: Exception) {}
        captureThread = null
        captureHandler = null
        synchronized(frameLock) {
            latestBitmap?.recycle()
            latestBitmap = null
        }
    }

    private fun setupMediaProjection(resultCode: Int, data: Intent) {
        releaseMediaProjection()
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val mp = mpm.getMediaProjection(resultCode, data)
        mediaProjection = mp

        captureThread = HandlerThread("TileCaptureThread").apply { start() }
        captureHandler = Handler(captureThread!!.looper)

        mp.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                if (mediaProjection === mp) {
                    autoRunning = false
                    autoSoiRunning = false
                    mainHandler.post { stopSelf() }
                }
            }
        }, captureHandler)

        imageReader = ImageReader.newInstance(screenW, screenH, PixelFormat.RGBA_8888, 2)
        imageReader?.setOnImageAvailableListener({ reader ->
            val img = try { reader.acquireLatestImage() } catch (_: Exception) { null } ?: return@setOnImageAvailableListener
            val now = System.currentTimeMillis()
            if (!urgentCapture && now - lastFrameTick < 22L) {
                img.close()
                return@setOnImageAvailableListener
            }
            lastFrameTick = now
            try {
                val plane = img.planes[0]
                val buf = plane.buffer
                val pixelStride = plane.pixelStride
                val rowStride = plane.rowStride
                val rowPadding = rowStride - pixelStride * screenW
                val rawBmp = Bitmap.createBitmap(
                    screenW + rowPadding / pixelStride,
                    screenH,
                    Bitmap.Config.ARGB_8888
                )
                rawBmp.copyPixelsFromBuffer(buf)
                val clean = Bitmap.createBitmap(rawBmp, 0, 0, screenW, screenH)
                if (clean !== rawBmp) rawBmp.recycle()

                synchronized(frameLock) {
                    latestBitmap?.recycle()
                    latestBitmap = clean
                    frameSeq++
                }
            } catch (_: Exception) {
            } finally {
                img.close()
            }
        }, captureHandler)

        virtualDisplay = mp.createVirtualDisplay(
            "TileAutoCapture",
            screenW, screenH, screenDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader?.surface, null, captureHandler
        )
    }

    private fun getSnapshotCopy(): Bitmap? {
        synchronized(frameLock) {
            val b = latestBitmap ?: return null
            if (b.isRecycled) return null
            return b.copy(Bitmap.Config.ARGB_8888, false)
        }
    }

    private fun setSettledHudSnapshot(bmp: Bitmap?) {
        synchronized(settledLock) {
            settledHudBitmap?.recycle()
            settledHudBitmap = bmp
        }
    }

    private fun updateHeaderText() {
        val lockIcon = if (cfg.autoSyncFrame) "🔄" else "🔒"
        val thStr = "%.2f".format(cfg.matchThreshold)
        val bTag = if (cfg.burstEnabled) "⚡" else ""
        mainHandler.post {
            headerText?.text = "🚀 TILE v100 $bTag$lockIcon Sâu:${cfg.lookaheadDepth} Ng:$thStr"
        }
    }

    private fun syncFramesIfNeeded(snap: Bitmap): Boolean {
        if (!cfg.autoSyncFrame) return false
        val det = TileSolver.autoDetectFrames(snap) ?: return false
        val cur = cfg.trayRect
        val delta = maxOf(
            abs(det.trayRect.left - cur.left),
            abs(det.trayRect.top - cur.top),
            abs(det.trayRect.right - cur.right),
            abs(det.trayRect.bottom - cur.bottom)
        )
        if (delta > 16f) {
            cfg.boardRect = det.boardRect
            cfg.trayRect = det.trayRect
            failedTapsUntil.clear()
            return true
        }
        return false
    }

    private fun barOverlapsGame(): Boolean {
        val p = barParams ?: return false
        val h = barView?.height ?: 190
        val barTop = p.y.toFloat()
        val barBot = barTop + h
        val ovB = barBot > cfg.boardRect.top - 10f && barTop < cfg.boardRect.bottom + 10f
        val ovT = barBot > cfg.trayRect.top - 10f && barTop < cfg.trayRect.bottom + 10f
        return ovB || ovT
    }

    // Chụp siêu nhanh: nếu HUD & thanh nổi không che game thì lấy thẳng khung hình mới nhất (~5ms!)
    private fun captureCleanSnapshot(forceHideBar: Boolean = false): Bitmap? {
        val hideBar = forceHideBar || barOverlapsGame()
        val hudVisible = hudView?.visibility == View.VISIBLE

        if (!hideBar && !hudVisible) {
            return getSnapshotCopy()
        }

        urgentCapture = true
        try {
            val seqBefore = frameSeq
            val latch = CountDownLatch(1)
            mainHandler.post {
                hudView?.visibility = View.GONE
                if (hideBar) barView?.visibility = View.GONE
                latch.countDown()
            }
            latch.await(110L, TimeUnit.MILLISECONDS)

            var waited = 0
            while (frameSeq == seqBefore && waited < 170) {
                Thread.sleep(15L)
                waited += 15
            }
            Thread.sleep(18L)
            return getSnapshotCopy()
        } finally {
            urgentCapture = false
        }
    }

    private fun updateKeepScreenOn() {
        mainHandler.post {
            val v = barView ?: return@post
            val p = barParams ?: return@post
            val keep = autoRunning || autoSoiRunning
            val newFlags = if (keep) {
                p.flags or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            } else {
                p.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON.inv()
            }
            if (newFlags != p.flags) {
                p.flags = newFlags
                try { wm.updateViewLayout(v, p) } catch (_: Exception) {}
            }
        }
    }

    private fun updateStatus(msg: String) {
        mainHandler.post { statusText?.text = msg }
    }

    private fun showHudOverlay() {
        if (hudView != null) return
        val hud = TileHudView(this).apply {
            visibility = if (cfg.hudEnabled) View.VISIBLE else View.GONE
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        hudView = hud
        wm.addView(hud, params)
    }

    private fun showControlBar() {
        if (barView != null) return

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(12, 10, 12, 10)
            background = GradientDrawable().apply {
                setColor(Color.argb(242, 14, 22, 34))
                cornerRadius = 22f
                setStroke(3, Color.rgb(95, 245, 255))
            }
        }

        val header = TextView(this).apply {
            text = "🚀 TILE v100 ⚡🔒 Sâu:${cfg.lookaheadDepth} Ng:${"%.2f".format(cfg.matchThreshold)}"
            setTextColor(Color.rgb(100, 245, 255))
            textSize = 10.5f
        }
        headerText = header

        statusText = TextView(this).apply {
            text = "v100 Turbo AI sẵn sàng! Bấm 🎯 TỰ CĂN rồi SOI / AUTO."
            setTextColor(Color.rgb(225, 245, 255))
            textSize = 10.5f
        }

        val row1 = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; setPadding(0, 7, 0, 0) }
        val row2 = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; setPadding(0, 5, 0, 0) }

        fun makeBtn(label: String, bgColor: Int, onClick: () -> Unit): Button {
            return Button(this).apply {
                text = label
                textSize = 9.5f
                setTextColor(Color.WHITE)
                setPadding(8, 5, 8, 5)
                minWidth = 0; minimumWidth = 0; minHeight = 0; minimumHeight = 0
                background = GradientDrawable().apply { setColor(bgColor); cornerRadius = 12f }
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { setMargins(3, 0, 3, 0) }
                setOnClickListener { onClick() }
            }
        }

        btnAuto = makeBtn("▶ AUTO", Color.rgb(24, 150, 95)) {
            autoRunning = !autoRunning
            if (autoRunning) {
                autoSoiRunning = false
                btnAutoSoi?.text = "👁 A-SOI"
                btnAuto?.text = "⏹ DỪNG"
                setSettledHudSnapshot(null)
                failedTapsUntil.clear()
                lastTappedKey = null
                lastBoardCount = -1
                lastTrayCount = -1
                emptyBoardTicks = 0
                if (cfg.turboAutoNoHud) {
                    hudView?.visibility = View.GONE
                    hudView?.clearAnalysis()
                }
                updateKeepScreenOn()
                updateStatus("🚀 v100 Turbo AI đang cày siêu tốc...")
                runAutoLoop()
            } else {
                btnAuto?.text = "▶ AUTO"
                updateKeepScreenOn()
                updateStatus("Đã dừng AUTO.")
            }
        }

        btnAutoSoi = makeBtn("👁 A-SOI", Color.rgb(138, 68, 205)) {
            autoSoiRunning = !autoSoiRunning
            if (autoSoiRunning) {
                autoRunning = false
                btnAuto?.text = "▶ AUTO"
                btnAutoSoi?.text = "⏹ A-SOI"
                cfg.hudEnabled = true; btnHud?.text = "HUD"
                setSettledHudSnapshot(null)
                updateKeepScreenOn()
                updateStatus("👁 A-SOI: đang phân tích sâu 15 bước...")
                startAutoSoiWatcher()
            } else {
                btnAutoSoi?.text = "👁 A-SOI"
                setSettledHudSnapshot(null)
                updateKeepScreenOn()
                updateStatus("Đã tắt A-SOI.")
            }
        }

        val btnStep = makeBtn("1 NƯỚC", Color.rgb(42, 110, 190)) {
            if (!busyWorker) {
                autoSoiRunning = false; btnAutoSoi?.text = "👁 A-SOI"
                setSettledHudSnapshot(null)
                executeAutoTurn(isAuto = false)
            }
        }

        val btnScan = makeBtn("SOI", Color.rgb(75, 95, 165)) {
            if (!busyWorker) analyzeAndDrawHud("SOI")
        }

        val btnAutoCalib = makeBtn("🎯 TỰ CĂN", Color.rgb(210, 115, 25)) {
            if (!busyWorker) runQuickAutoCalibrate()
        }

        val btnCalib = makeBtn("KHUNG", Color.rgb(165, 110, 30)) {
            autoRunning = false; autoSoiRunning = false
            btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
            setSettledHudSnapshot(null); updateKeepScreenOn()
            openCalibration()
        }

        val btnNgDown = makeBtn("-Ng", Color.rgb(72, 88, 115)) {
            cfg.matchThreshold = (cfg.matchThreshold - 0.02f).coerceIn(0.12f, 0.44f)
            updateHeaderText()
            updateStatus("Khắt khe hơn: Ngưỡng = ${"%.2f".format(cfg.matchThreshold)}")
            if (!busyWorker && cfg.hudEnabled && !autoRunning) analyzeAndDrawHud("SOI")
        }

        val btnNgUp = makeBtn("+Ng", Color.rgb(72, 88, 115)) {
            cfg.matchThreshold = (cfg.matchThreshold + 0.02f).coerceIn(0.12f, 0.44f)
            updateHeaderText()
            updateStatus("Thoáng hơn: Ngưỡng = ${"%.2f".format(cfg.matchThreshold)}")
            if (!busyWorker && cfg.hudEnabled && !autoRunning) analyzeAndDrawHud("SOI")
        }

        btnHud = makeBtn(if (cfg.hudEnabled) "HUD" else "ẨN", Color.rgb(25, 130, 155)) {
            val next = !cfg.hudEnabled
            cfg.hudEnabled = next
            btnHud?.text = if (next) "HUD" else "ẨN"
            hudView?.visibility = if (next) View.VISIBLE else View.GONE
            if (!next) {
                hudView?.clearAnalysis()
                if (autoSoiRunning) {
                    autoSoiRunning = false; btnAutoSoi?.text = "👁 A-SOI"
                    setSettledHudSnapshot(null); updateKeepScreenOn()
                }
            }
        }

        val btnClose = makeBtn("X", Color.rgb(185, 42, 48)) {
            autoRunning = false; autoSoiRunning = false
            stopSelf()
        }

        row1.addView(btnAuto); row1.addView(btnAutoSoi); row1.addView(btnStep); row1.addView(btnScan)
        row2.addView(btnAutoCalib); row2.addView(btnCalib); row2.addView(btnNgDown); row2.addView(btnNgUp); row2.addView(btnHud); row2.addView(btnClose)
        root.addView(header); root.addView(statusText); root.addView(row1); root.addView(row2)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 20; y = 32
        }

        var dX = 0f; var dY = 0f; var sX = 0; var sY = 0
        header.setOnTouchListener { _, ev ->
            when (ev.action) {
                MotionEvent.ACTION_DOWN -> { sX = params.x; sY = params.y; dX = ev.rawX; dY = ev.rawY; true }
                MotionEvent.ACTION_MOVE -> {
                    params.x = sX + (ev.rawX - dX).toInt()
                    params.y = sY + (ev.rawY - dY).toInt()
                    wm.updateViewLayout(root, params); true
                }
                else -> false
            }
        }

        barView = root; barParams = params
        wm.addView(root, params)
    }

    private fun runQuickAutoCalibrate() {
        autoRunning = false; autoSoiRunning = false
        btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
        setSettledHudSnapshot(null); updateKeepScreenOn()

        busyWorker = true
        updateStatus("🎯 Đang tự tìm thanh khay 7 ô & bàn chơi...")
        Thread {
            try {
                val snap = captureCleanSnapshot(forceHideBar = true)
                if (snap == null) {
                    updateStatus("⚠ Chưa chụp được màn hình game.")
                    return@Thread
                }
                val det = TileSolver.autoDetectFrames(snap)
                if (det == null) {
                    snap.recycle()
                    updateStatus("⚠ Không thấy thanh khay tối — bấm KHUNG kéo tay.")
                    return@Thread
                }
                cfg.boardRect = det.boardRect
                cfg.trayRect = det.trayRect
                failedTapsUntil.clear()

                val scan = TileSolver.scanScreen(snap, cfg)
                val mv = TileSolver.findBestTap(scan, cfg)
                snap.recycle()

                mainHandler.post {
                    cfg.hudEnabled = true; btnHud?.text = "HUD"
                    hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, "TỰ CĂN")
                    hudView?.visibility = View.VISIBLE
                    updateStatus("✅ Bàn:${scan.boardTiles.size} thẻ (${scan.groupCount} loại) | Khay:${scan.trayTiles.size}/7")
                }
            } finally {
                mainHandler.post { barView?.visibility = View.VISIBLE }
                busyWorker = false
            }
        }.start()
    }

    private fun openCalibration() {
        if (calibOverlay != null) return
        hudView?.visibility = View.GONE
        hudView?.clearAnalysis()

        val container = FrameLayout(this)
        val calibView = CalibrationView(this, cfg.boardRect, cfg.trayRect)
        container.addView(calibView)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER; setPadding(0, 0, 0, 70)
        }

        val btnAutoSnap = Button(this).apply {
            text = "🎯 TỰ ĐO"
            setBackgroundColor(Color.rgb(215, 120, 25)); setTextColor(Color.WHITE)
            setOnClickListener {
                Thread {
                    urgentCapture = true
                    val seqBefore = frameSeq
                    val hideLatch = CountDownLatch(1)
                    mainHandler.post {
                        container.visibility = View.GONE; barView?.visibility = View.GONE; hideLatch.countDown()
                    }
                    hideLatch.await(120L, TimeUnit.MILLISECONDS)
                    var waited = 0
                    while (frameSeq == seqBefore && waited < 200) { Thread.sleep(20L); waited += 20 }
                    Thread.sleep(25L)
                    val snap = getSnapshotCopy()
                    urgentCapture = false
                    val det = if (snap != null) TileSolver.autoDetectFrames(snap) else null
                    snap?.recycle()

                    mainHandler.post {
                        container.visibility = View.VISIBLE; barView?.visibility = View.VISIBLE
                        if (det != null) {
                            calibView.setRects(det.boardRect, det.trayRect)
                            Toast.makeText(this@OverlayService, "🎯 Đã bắt khung! Kéo chỉnh thêm nếu cần rồi bấm LƯU.", Toast.LENGTH_SHORT).show()
                        } else {
                            Toast.makeText(this@OverlayService, "Không tự bắt được, kéo 2 chấm trắng căn tay nhé.", Toast.LENGTH_SHORT).show()
                        }
                    }
                }.start()
            }
        }

        val btnSave = Button(this).apply {
            text = "🔒 LƯU & KHÓA"
            setBackgroundColor(Color.rgb(24, 155, 95)); setTextColor(Color.WHITE)
            setOnClickListener {
                cfg.boardRect = calibView.boardRect
                cfg.trayRect = calibView.trayRect
                cfg.autoSyncFrame = false
                failedTapsUntil.clear()
                updateHeaderText()
                closeCalibration()
                analyzeAndDrawHud("🔒 KHUNG TAY")
            }
        }

        val btnCancel = Button(this).apply {
            text = "✖ HỦY"
            setBackgroundColor(Color.rgb(175, 45, 45)); setTextColor(Color.WHITE)
            setOnClickListener {
                closeCalibration()
                if (cfg.hudEnabled) hudView?.visibility = View.VISIBLE
            }
        }

        btnRow.addView(btnAutoSnap); btnRow.addView(btnSave); btnRow.addView(btnCancel)
        container.addView(btnRow, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }

        calibOverlay = container
        wm.addView(container, params)
    }

    private fun closeCalibration() {
        calibOverlay?.let { try { wm.removeView(it) } catch (_: Exception) {}; calibOverlay = null }
    }

    private fun analyzeAndDrawHud(banner: String) {
        busyWorker = true
        Thread {
            try {
                val snap = captureCleanSnapshot(forceHideBar = false)
                if (snap == null) {
                    updateStatus("⚠ Chưa có khung hình game, chạm nhẹ vào màn hình.")
                    return@Thread
                }
                syncFramesIfNeeded(snap)
                val scan = TileSolver.scanScreen(snap, cfg)
                val mv = TileSolver.findBestTap(scan, cfg)
                snap.recycle()

                mainHandler.post {
                    barView?.visibility = View.VISIBLE
                    cfg.hudEnabled = true; btnHud?.text = "HUD"
                    hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, banner)
                    hudView?.visibility = View.VISIBLE
                    updateStatus("${mv.reason} | Bàn:${scan.boardTiles.size} (${scan.groupCount} loại)")
                }
            } finally {
                busyWorker = false
            }
        }.start()
    }

    private fun startAutoSoiWatcher() {
        Thread {
            performAutoSoiRefresh()
            while (autoSoiRunning && !autoRunning) {
                Thread.sleep(150L)
                if (!autoSoiRunning || autoRunning) break
                if (busyWorker) continue

                val live = getSnapshotCopy() ?: continue
                var changed = 0
                synchronized(settledLock) {
                    val ref = settledHudBitmap
                    changed = if (ref == null || ref.isRecycled) 999
                    else TileSolver.countChangedSamples(ref, live, cfg.boardRect, cfg.trayRect)
                }
                if (changed < 3) { live.recycle(); continue }

                var prev = live; var stableTicks = 0; var guard = 0
                while (autoSoiRunning && !autoRunning && stableTicks < 2 && guard < 8) {
                    Thread.sleep(95L); guard++
                    val cur = getSnapshotCopy() ?: break
                    val d = TileSolver.countChangedSamples(prev, cur, cfg.boardRect, cfg.trayRect)
                    prev.recycle(); prev = cur
                    if (d <= 1) stableTicks++ else stableTicks = 0
                }
                prev.recycle()
                if (autoSoiRunning && !autoRunning) performAutoSoiRefresh()
            }
        }.start()
    }

    private fun performAutoSoiRefresh() {
        if (!autoSoiRunning || autoRunning) return
        busyWorker = true
        try {
            val snap = captureCleanSnapshot(forceHideBar = false)
            if (snap != null) {
                syncFramesIfNeeded(snap)
                val scan = TileSolver.scanScreen(snap, cfg)
                val mv = TileSolver.findBestTap(scan, cfg)
                snap.recycle()

                val drawLatch = CountDownLatch(1)
                mainHandler.post {
                    barView?.visibility = View.VISIBLE
                    if (autoSoiRunning && cfg.hudEnabled) {
                        hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, "AUTO SOI")
                        hudView?.visibility = View.VISIBLE
                    }
                    updateStatus("👁 ${mv.reason} | Khay:${scan.trayTiles.size}/7")
                    drawLatch.countDown()
                }
                drawLatch.await(110L, TimeUnit.MILLISECONDS)
                Thread.sleep(75L)
                setSettledHudSnapshot(getSnapshotCopy())
            }
        } finally {
            mainHandler.post { barView?.visibility = View.VISIBLE }
            busyWorker = false
        }
    }

    private fun runAutoLoop() {
        if (!autoRunning) return
        if (!busyWorker) executeAutoTurn(isAuto = true)
    }

    // Luồng TURBO 1-QUÉT/LƯỢT + BẮN LIÊN THANH BỘ 3 -> nhanh gấp 3-4 lần v2.0!
    private fun executeAutoTurn(isAuto: Boolean) {
        val acc = TileAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (TileAuto v100)!")
            autoRunning = false
            mainHandler.post { btnAuto?.text = "▶ AUTO" }
            updateKeepScreenOn()
            return
        }

        busyWorker = true
        Thread {
            var nextDelay = cfg.tapDelayMs
            try {
                val snap = captureCleanSnapshot(forceHideBar = false)
                if (snap == null) {
                    updateStatus("⏳ Đang chờ khung hình game...")
                    nextDelay = 350L
                    return@Thread
                }

                syncFramesIfNeeded(snap)
                val scan = TileSolver.scanScreen(snap, cfg)

                if (scan.isGameOverDim) {
                    snap.recycle()
                    autoRunning = false
                    mainHandler.post { btnAuto?.text = "▶ AUTO" }
                    updateKeepScreenOn()
                    updateStatus("⏸ Màn hình xám GAME OVER — đã tự dừng!")
                    return@Thread
                }

                if (scan.boardTiles.isEmpty()) {
                    emptyBoardTicks++
                    if (isAuto && cfg.autoNextLevel && emptyBoardTicks >= 3) {
                        val btnPos = TileSolver.findNextButton(snap)
                        if (btnPos != null) {
                            emptyBoardTicks = 0
                            updateStatus("⏭ Đang bấm nút qua màn / Next...")
                            val tapLatch = CountDownLatch(1)
                            mainHandler.post {
                                if (!acc.performTap(btnPos.first, btnPos.second) { tapLatch.countDown() }) {
                                    tapLatch.countDown()
                                }
                            }
                            tapLatch.await(600L, TimeUnit.MILLISECONDS)
                            snap.recycle()
                            nextDelay = 1600L
                            return@Thread
                        }
                    }
                    snap.recycle()
                    updateStatus("⏳ Đang chờ màn mới / thẻ sáng...")
                    nextDelay = 850L
                    return@Thread
                }
                emptyBoardTicks = 0
                snap.recycle()

                val nowMs = SystemClock.uptimeMillis()
                // Dọn các thẻ blacklist đã hết hạn 5 giây
                val expIter = failedTapsUntil.entries.iterator()
                while (expIter.hasNext()) {
                    if (expIter.next().value <= nowMs) expIter.remove()
                }

                // Kiểm tra nhanh xem cú chạm ở lượt trước có bị kẹt không (KHÔNG tốn thêm 1 lần quét riêng!)
                val prevKey = lastTappedKey
                if (isAuto && prevKey != null &&
                    scan.boardTiles.size == lastBoardCount &&
                    scan.trayTiles.size == lastTrayCount &&
                    scan.boardTiles.any { Pair((it.cx / 28f).toInt(), (it.cy / 28f).toInt()) == prevKey }
                ) {
                    failedTapsUntil[prevKey] = nowMs + 5000L
                }

                var mv = TileSolver.findBestTap(scan, cfg, failedTapsUntil.keys)
                if (mv.tile == null && !mv.dangerStop && failedTapsUntil.isNotEmpty()) {
                    failedTapsUntil.clear()
                    mv = TileSolver.findBestTap(scan, cfg)
                }

                if (mv.dangerStop) {
                    autoRunning = false
                    mainHandler.post {
                        btnAuto?.text = "▶ AUTO"
                        if (cfg.hudEnabled) {
                            hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, "DỪNG AN TOÀN")
                            hudView?.visibility = View.VISIBLE
                        }
                    }
                    updateKeepScreenOn()
                    updateStatus(mv.reason)
                    return@Thread
                }

                val target = mv.tile
                if (target == null) {
                    updateStatus("⏳ ${mv.reason}")
                    nextDelay = 700L
                    return@Thread
                }

                // Chỉ vẽ HUD khi bấm 1 NƯỚC hoặc khi người dùng tắt chế độ Turbo ẩn HUD
                if (cfg.hudEnabled && (!isAuto || !cfg.turboAutoNoHud)) {
                    mainHandler.post {
                        hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, if (isAuto) "AUTO" else "1 NƯỚC")
                        hudView?.visibility = View.VISIBLE
                    }
                    Thread.sleep(if (isAuto) 55L else 140L)
                    mainHandler.post { hudView?.visibility = View.GONE }
                    Thread.sleep(20L)
                }

                val burstPts = if (isAuto && cfg.burstEnabled && mv.burstTiles.size >= 2) {
                    mv.burstTiles.map { Pair(it.cx, it.cy) }
                } else {
                    listOf(Pair(target.cx, target.cy))
                }

                lastBoardCount = scan.boardTiles.size
                lastTrayCount = scan.trayTiles.size
                lastTappedKey = if (burstPts.size == 1) {
                    Pair((target.cx / 28f).toInt(), (target.cy / 28f).toInt())
                } else null

                val tapLatch = CountDownLatch(1)
                mainHandler.post {
                    val ok = if (burstPts.size > 1) {
                        acc.performBurstTaps(burstPts, 95L) { tapLatch.countDown() }
                    } else {
                        acc.performTap(target.cx, target.cy, 40L) { tapLatch.countDown() }
                    }
                    if (!ok) tapLatch.countDown()
                }
                tapLatch.await(1500L, TimeUnit.MILLISECONDS)

                updateStatus("${mv.reason} | Khay:${scan.trayTiles.size}/7")

                // Nếu vừa ăn bộ 3 (burst >= 2 hoặc khay đang có 2) -> chờ thêm 120ms để 3 thẻ nổ sạch khỏi khay
                val willClearNow = burstPts.size >= 2 || mv.reason.startsWith("🔥")
                nextDelay = if (willClearNow) (cfg.tapDelayMs + 125L) else cfg.tapDelayMs

                if (!isAuto && cfg.hudEnabled) {
                    Thread.sleep(nextDelay)
                    val afterSnap = captureCleanSnapshot(forceHideBar = false)
                    if (afterSnap != null) {
                        val afterScan = TileSolver.scanScreen(afterSnap, cfg)
                        val nextMv = TileSolver.findBestTap(afterScan, cfg)
                        afterSnap.recycle()
                        mainHandler.post {
                            hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, afterScan, nextMv, "TIẾP")
                            hudView?.visibility = View.VISIBLE
                        }
                    }
                }
            } finally {
                mainHandler.post { barView?.visibility = View.VISIBLE }
                busyWorker = false
            }

            if (isAuto && autoRunning) {
                mainHandler.postDelayed({ runAutoLoop() }, nextDelay)
            }
        }.start()
    }

    override fun onDestroy() {
        super.onDestroy()
        autoRunning = false; autoSoiRunning = false
        setSettledHudSnapshot(null)
        closeCalibration()
        hudView?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        barView?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        releaseMediaProjection()
    }
}
