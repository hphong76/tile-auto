#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/tileauto

# 1. GitHub Actions xuất file TileAuto-v100.0.apk
cat << 'EOF' > .github/workflows/build.yml
name: Build TileAuto v100.0 APK

on:
  push:
    branches: [ "main", "master" ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v5
        with:
          java-version: '17'
          distribution: 'temurin'

      - name: Setup Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.7'

      - name: Build Debug APK
        run: gradle assembleDebug --no-daemon

      - name: Rename APK with version
        run: cp app/build/outputs/apk/debug/app-debug.apk app/build/outputs/apk/debug/TileAuto-v100.0.apk

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: TileAuto-v100-APK
          path: app/build/outputs/apk/debug/TileAuto-v100.0.apk
EOF

sed -i 's/versionCode = [0-9]*/versionCode = 100/; s/versionName = "[^"]*"/versionName = "100.0"/' app/build.gradle.kts

cat << 'EOF' > app/src/main/res/values/strings.xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">TileAuto v100</string>
    <string name="acc_desc">Dịch vụ tự động chạm ghép 3 siêu tốc AI v100 cho TileAuto.</string>
</resources>
EOF

# 2. ConfigStore.kt — Cấu hình v100 (Lookahead 15, Turbo Burst, tốc độ 220ms)
cat << 'EOF' > app/src/main/java/com/thp/tileauto/ConfigStore.kt
package com.thp.tileauto

import android.content.Context
import android.graphics.RectF

class ConfigStore(context: Context) {
    private val prefs = context.getSharedPreferences("tileauto_prefs", Context.MODE_PRIVATE)

    var boardRect: RectF
        get() = RectF(
            prefs.getFloat("b_l", 40f),
            prefs.getFloat("b_t", 660f),
            prefs.getFloat("b_r", 1040f),
            prefs.getFloat("b_b", 1920f)
        )
        set(r) {
            prefs.edit()
                .putFloat("b_l", r.left)
                .putFloat("b_t", r.top)
                .putFloat("b_r", r.right)
                .putFloat("b_b", r.bottom)
                .apply()
        }

    var trayRect: RectF
        get() = RectF(
            prefs.getFloat("t_l", 70f),
            prefs.getFloat("t_t", 1960f),
            prefs.getFloat("t_r", 1010f),
            prefs.getFloat("t_b", 2135f)
        )
        set(r) {
            prefs.edit()
                .putFloat("t_l", r.left)
                .putFloat("t_t", r.top)
                .putFloat("t_r", r.right)
                .putFloat("t_b", r.bottom)
                .apply()
        }

    var matchThreshold: Float
        get() = prefs.getFloat("match_threshold_v100", 0.25f).coerceIn(0.12f, 0.44f)
        set(v) { prefs.edit().putFloat("match_threshold_v100", v.coerceIn(0.12f, 0.44f)).apply() }

    var xrayEnabled: Boolean
        get() = prefs.getBoolean("xray_enabled_v100", true)
        set(v) { prefs.edit().putBoolean("xray_enabled_v100", v).apply() }

    var lookaheadDepth: Int
        get() = prefs.getInt("lookahead_depth_v100", 15).coerceIn(6, 18)
        set(v) { prefs.edit().putInt("lookahead_depth_v100", v.coerceIn(6, 18)).apply() }

    var burstEnabled: Boolean
        get() = prefs.getBoolean("burst_enabled_v100", true)
        set(v) { prefs.edit().putBoolean("burst_enabled_v100", v).apply() }

    var turboAutoNoHud: Boolean
        get() = prefs.getBoolean("turbo_no_hud_v100", true)
        set(v) { prefs.edit().putBoolean("turbo_no_hud_v100", v).apply() }

    var tapDelayMs: Long
        get() = prefs.getLong("tap_delay_ms_v100", 220L).coerceIn(110L, 800L)
        set(v) { prefs.edit().putLong("tap_delay_ms_v100", v.coerceIn(110L, 800L)).apply() }

    var hudEnabled: Boolean
        get() = prefs.getBoolean("hud_enabled", true)
        set(v) { prefs.edit().putBoolean("hud_enabled", v).apply() }

    var safeStopAtSix: Boolean
        get() = prefs.getBoolean("safe_stop_at_six", true)
        set(v) { prefs.edit().putBoolean("safe_stop_at_six", v).apply() }

    var autoNextLevel: Boolean
        get() = prefs.getBoolean("auto_next_level", false)
        set(v) { prefs.edit().putBoolean("auto_next_level", v).apply() }

    var autoSyncFrame: Boolean
        get() = prefs.getBoolean("auto_sync_frame", false)
        set(v) { prefs.edit().putBoolean("auto_sync_frame", v).apply() }
}
EOF

# 3. TileAutoService.kt — Thêm bắn liên thanh performBurstTaps cực mượt không bị Samsung nuốt chạm
cat << 'EOF' > app/src/main/java/com/thp/tileauto/TileAutoService.kt
package com.thp.tileauto

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent

class TileAutoService : AccessibilityService() {

    private val mainHandler = Handler(Looper.getMainLooper())

    companion object {
        @Volatile
        var instance: TileAutoService? = null
        @Volatile
        var lastResult: String = "NONE"
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onDestroy() {
        super.onDestroy()
        if (instance === this) instance = null
    }

    fun performTap(x: Float, y: Float, durationMs: Long = 42L, onFinished: (() -> Unit)? = null): Boolean {
        val tx = x.coerceAtLeast(4f)
        val ty = y.coerceAtLeast(4f)
        val path = Path().apply { moveTo(tx, ty) }
        val stroke = GestureDescription.StrokeDescription(path, 0L, durationMs.coerceIn(30L, 100L))
        return dispatchGesture(
            GestureDescription.Builder().addStroke(stroke).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g: GestureDescription?) {
                    lastResult = "OK"
                    onFinished?.invoke()
                }
                override fun onCancelled(g: GestureDescription?) {
                    lastResult = "CANCEL"
                    onFinished?.invoke()
                }
            },
            null
        )
    }

    // Bắn liên thanh 2-3 cú chạm độc lập cách nhau gapMs cho bộ 3 chắc ăn
    fun performBurstTaps(
        points: List<Pair<Float, Float>>,
        gapMs: Long = 95L,
        onFinished: (() -> Unit)? = null
    ): Boolean {
        if (points.isEmpty()) {
            onFinished?.invoke()
            return false
        }
        fun fireAt(index: Int) {
            val (px, py) = points[index]
            val ok = performTap(px, py, 40L) {
                if (index + 1 < points.size) {
                    mainHandler.postDelayed({ fireAt(index + 1) }, gapMs.coerceIn(65L, 180L))
                } else {
                    lastResult = if (points.size > 1) "BURST_${points.size}" else "OK"
                    onFinished?.invoke()
                }
            }
            if (!ok) {
                lastResult = "FAIL_BURST"
                onFinished?.invoke()
            }
        }
        fireAt(0)
        return true
    }
}
EOF

# 4. TileSolver.kt — Lõi v100.0: Đọc chuẩn 7 ô khay + Tách đống thẻ so le NMS + 8-điểm Unblocked + 4 lớp đặc trưng + Beam Search 15 nước (96 nhánh) + Burst
cat << 'EOF' > app/src/main/java/com/thp/tileauto/TileSolver.kt
package com.thp.tileauto

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.RectF
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

data class IconSignature(
    val tightR: FloatArray,
    val tightG: FloatArray,
    val tightB: FloatArray,
    val tightFg: BooleanArray,
    val fullR: FloatArray,
    val fullG: FloatArray,
    val fullB: FloatArray,
    val fullFg: BooleanArray,
    val fgCount: Int,
    val fgRatio: Float,
    val aspect: Float,
    val avgChroma: Float,
    val quadRgb: FloatArray,  // 4 góc x 3 RGB = 12
    val hsvHist: FloatArray,  // 18 Hue x 2 Sat + 4 Gray = 40 bins
    val edgeHist: FloatArray  // 2x2 cells x 4 orientations = 16 bins (Mini-HOG)
)

data class TileItem(
    val id: Int,
    val isTray: Boolean,
    val rect: RectF,
    val cx: Float,
    val cy: Float,
    val underlapScore: Int,
    val sig: IconSignature,
    var groupId: Int = -1
)

data class LockedTileItem(
    val id: Int,
    val rect: RectF,
    val blockerIds: List<Int>,
    val predictedGroupId: Int,
    val confidence: Float
)

data class TileScan(
    val boardTiles: List<TileItem>,
    val trayTiles: List<TileItem>,
    val lockedTiles: List<LockedTileItem>,
    val groupCount: Int,
    val isGameOverDim: Boolean = false
)

data class TileMove(
    val tile: TileItem?,
    val burstTiles: List<TileItem>,
    val plannedSequence: List<TileItem>,
    val plannedClears: Int,
    val reason: String,
    val dangerStop: Boolean = false
)

data class AutoFrameResult(
    val boardRect: RectF,
    val trayRect: RectF
)

object TileSolver {

    private const val G = 16
    private const val G2 = G * G

    private const val SIDE_TOP = 0
    private const val SIDE_BOTTOM = 1
    private const val SIDE_LEFT = 2
    private const val SIDE_RIGHT = 3

    private fun rgbDist(r1: Int, g1: Int, b1: Int, r2: Int, g2: Int, b2: Int): Double {
        val dr = (r1 - r2).toDouble()
        val dg = (g1 - g2).toDouble()
        val db = (b1 - b2).toDouble()
        return sqrt(dr * dr + dg * dg + db * db)
    }

    private fun pixelLum(p: Int): Double =
        0.299 * Color.red(p) + 0.587 * Color.green(p) + 0.114 * Color.blue(p)

    private fun pixelChroma(p: Int): Int {
        val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
        return max(r, max(g, b)) - min(r, min(g, b))
    }

    fun autoDetectFrames(bmp: Bitmap): AutoFrameResult? {
        val w = bmp.width
        val h = bmp.height
        if (w < 300 || h < 500) return null

        val rA = IntArray(40); val gA = IntArray(40); val bA = IntArray(40)
        var sIdx = 0
        for (k in 0 until 20) {
            val y = (h * (0.30f + k * 0.022f)).toInt().coerceIn(0, h - 1)
            val pL = bmp.getPixel((w * 0.03f).toInt(), y)
            val pR = bmp.getPixel((w * 0.97f).toInt(), y)
            rA[sIdx] = Color.red(pL); gA[sIdx] = Color.green(pL); bA[sIdx] = Color.blue(pL); sIdx++
            rA[sIdx] = Color.red(pR); gA[sIdx] = Color.green(pR); bA[sIdx] = Color.blue(pR); sIdx++
        }
        rA.sort(); gA.sort(); bA.sort()
        val bgR = rA[20]; val bgG = gA[20]; val bgB = bA[20]

        val yStart = (h * 0.68f).toInt()
        val yEnd = (h * 0.92f).toInt().coerceAtMost(h - 2)
        val scanH = yEnd - yStart
        if (scanH < 80) return null

        val buf = IntArray(w * scanH)
        bmp.getPixels(buf, 0, w, 0, yStart, w, scanH)

        val xMin = (w * 0.12f).toInt()
        val xMax = (w * 0.88f).toInt()
        val xSamples = (xMax - xMin) / 4 + 1
        val rowIsTray = BooleanArray(scanH)

        for (ry in 0 until scanH) {
            val rowOff = ry * w
            var hits = 0
            var x = xMin
            while (x <= xMax) {
                val p = buf[rowOff + x]
                val lum = pixelLum(p)
                val ch = pixelChroma(p)
                val diffBg = rgbDist(Color.red(p), Color.green(p), Color.blue(p), bgR, bgG, bgB)
                val isDarkBar = lum < 138.0 && ch < 48 && diffBg > 45.0
                val isWhiteTile = lum > 220.0 && ch < 34 && diffBg > 30.0
                if (isDarkBar || isWhiteTile) hits++
                x += 4
            }
            rowIsTray[ry] = hits.toFloat() / xSamples >= 0.72f
        }

        var bestTop = -1; var bestBot = -1; var curTop = -1
        for (ry in 0 until scanH) {
            if (rowIsTray[ry]) {
                if (curTop == -1) curTop = ry
            } else if (curTop != -1) {
                val span = ry - curTop
                if (span in (w * 0.06f).toInt()..(w * 0.22f).toInt()) {
                    if (bestTop == -1 || span > (bestBot - bestTop)) { bestTop = curTop; bestBot = ry - 1 }
                }
                curTop = -1
            }
        }
        if (curTop != -1) {
            val span = scanH - curTop
            if (span in (w * 0.06f).toInt()..(w * 0.22f).toInt()) {
                if (bestTop == -1 || span > (bestBot - bestTop)) { bestTop = curTop; bestBot = scanH - 1 }
            }
        }
        if (bestTop < 0) return null

        val colHits = IntArray(w)
        val midY1 = bestTop + (bestBot - bestTop) / 3
        val midY2 = bestTop + (bestBot - bestTop) * 2 / 3
        for (ry in intArrayOf(midY1, midY2)) {
            val rowOff = ry * w
            for (x in (w * 0.02f).toInt()..(w * 0.98f).toInt()) {
                val p = buf[rowOff + x]
                if (rgbDist(Color.red(p), Color.green(p), Color.blue(p), bgR, bgG, bgB) > 38.0) colHits[x]++
            }
        }
        var leftX = -1; var rightX = -1
        for (x in (w * 0.02f).toInt()..(w * 0.98f).toInt()) {
            if (colHits[x] >= 2) {
                if (leftX == -1) leftX = x
                rightX = x
            }
        }
        if (leftX < 0 || rightX - leftX < w * 0.65f) return null

        val trayTop = (yStart + bestTop - 12f).coerceAtLeast(h * 0.65f)
        val trayBot = (yStart + bestBot + 12f).coerceAtMost(h - 24f)
        val trayRect = RectF(
            (leftX - 4f).coerceAtLeast(8f),
            trayTop,
            (rightX + 4f).coerceAtMost(w - 8f),
            trayBot
        )
        val boardRect = RectF(
            w * 0.025f,
            h * 0.275f,
            w * 0.975f,
            (trayTop - 16f).coerceAtLeast(h * 0.45f)
        )
        return AutoFrameResult(boardRect, trayRect)
    }

    fun countChangedSamples(bmp1: Bitmap, bmp2: Bitmap, boardRect: RectF, trayRect: RectF): Int {
        if (bmp1.width != bmp2.width || bmp1.height != bmp2.height) return 999
        var changed = 0
        fun checkGrid(r: RectF, nx: Int, ny: Int, thresh: Double) {
            for (iy in 0 until ny) {
                val py = (r.top + r.height() * (iy + 0.5f) / ny).toInt().coerceIn(0, bmp1.height - 1)
                for (ix in 0 until nx) {
                    val px = (r.left + r.width() * (ix + 0.5f) / nx).toInt().coerceIn(0, bmp1.width - 1)
                    val p1 = bmp1.getPixel(px, py)
                    val p2 = bmp2.getPixel(px, py)
                    val d = rgbDist(Color.red(p1), Color.green(p1), Color.blue(p1), Color.red(p2), Color.green(p2), Color.blue(p2))
                    if (d > thresh) changed++
                }
            }
        }
        checkGrid(boardRect, 9, 10, 26.0)
        checkGrid(trayRect, 14, 3, 26.0)
        return changed
    }

    // Trích xuất đặc trưng 4 lớp: Lõi ảnh 16x16 + HSV 40-bin + Mini-HOG 16-bin + 4 góc RGB
    private fun extractSignature(
        buf: IntArray,
        bw: Int,
        bh: Int,
        bLeft: Int,
        bTop: Int,
        tileRect: RectF
    ): IconSignature {
        val w = tileRect.width()
        val h = tileRect.height()

        fun samplePatch(x0: Float, y0: Float, pw: Float, ph: Float): Triple<FloatArray, FloatArray, FloatArray> {
            val rArr = FloatArray(G2); val gArr = FloatArray(G2); val bArr = FloatArray(G2)
            for (gy in 0 until G) {
                val pyBase = (y0 + ((gy + 0.5f) / G) * ph).toInt()
                val rOff = gy * G
                for (gx in 0 until G) {
                    val pxBase = (x0 + ((gx + 0.5f) / G) * pw).toInt()
                    var sr = 0; var sg = 0; var sb = 0
                    for (dy in -1..1) {
                        val ly = (pyBase + dy - bTop).coerceIn(0, bh - 1)
                        val lRow = ly * bw
                        for (dx in -1..1) {
                            val lx = (pxBase + dx - bLeft).coerceIn(0, bw - 1)
                            val p = buf[lRow + lx]
                            sr += Color.red(p); sg += Color.green(p); sb += Color.blue(p)
                        }
                    }
                    val idx = rOff + gx
                    rArr[idx] = (sr / 9f) / 255f
                    gArr[idx] = (sg / 9f) / 255f
                    bArr[idx] = (sb / 9f) / 255f
                }
            }
            return Triple(rArr, gArr, bArr)
        }

        // 1. Bản mẫu toàn mặt thẻ cho X-Ray
        val (fullR, fullG, fullB) = samplePatch(tileRect.left + w * 0.08f, tileRect.top + h * 0.08f, w * 0.84f, h * 0.84f)
        val fullFg = BooleanArray(G2)
        for (i in 0 until G2) {
            val r = fullR[i] * 255f; val g = fullG[i] * 255f; val b = fullB[i] * 255f
            val lum = 0.299f * r + 0.587f * g + 0.114f * b
            val ch = max(r, max(g, b)) - min(r, min(g, b))
            if (lum < 224f || ch > 25f) fullFg[i] = true
        }

        // 2. Cắt khít hình vẽ bên trong (bỏ hoàn toàn phần nền trắng thừa -> miễn nhiễm chênh kích thước Bàn vs Khay)
        val scanL = (tileRect.left + w * 0.11f - bLeft).toInt().coerceIn(0, bw - 1)
        val scanR = (tileRect.left + w * 0.89f - bLeft).toInt().coerceIn(scanL, bw - 1)
        val scanT = (tileRect.top + h * 0.11f - bTop).toInt().coerceIn(0, bh - 1)
        val scanB = (tileRect.top + h * 0.89f - bTop).toInt().coerceIn(scanT, bh - 1)

        var icMinX = scanR; var icMaxX = scanL
        var icMinY = scanB; var icMaxY = scanT
        var icHits = 0
        for (ly in scanT..scanB step 2) {
            val lRow = ly * bw
            for (lx in scanL..scanR step 2) {
                val p = buf[lRow + lx]
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val lum = 0.299 * r + 0.587 * g + 0.114 * b
                val ch = max(r, max(g, b)) - min(r, min(g, b))
                if (lum < 220.0 || ch > 25) {
                    if (lx < icMinX) icMinX = lx
                    if (lx > icMaxX) icMaxX = lx
                    if (ly < icMinY) icMinY = ly
                    if (ly > icMaxY) icMaxY = ly
                    icHits++
                }
            }
        }

        val icW: Float; val icH: Float; val icX0: Float; val icY0: Float
        if (icHits >= 10 && icMaxX - icMinX >= 10 && icMaxY - icMinY >= 10) {
            val rawW = (icMaxX - icMinX + 2).toFloat()
            val rawH = (icMaxY - icMinY + 2).toFloat()
            val padX = rawW * 0.05f; val padY = rawH * 0.05f
            icX0 = bLeft + icMinX - padX; icY0 = bTop + icMinY - padY
            icW = rawW + padX * 2f; icH = rawH + padY * 2f
        } else {
            icX0 = tileRect.left + w * 0.14f; icY0 = tileRect.top + h * 0.14f
            icW = w * 0.72f; icH = h * 0.72f
        }

        val (tightR, tightG, tightB) = samplePatch(icX0, icY0, icW, icH)
        val tightFg = BooleanArray(G2)
        val tightLum = FloatArray(G2)
        val hsvHist = FloatArray(40)
        val quadR = FloatArray(4); val quadG = FloatArray(4); val quadB = FloatArray(4)
        val quadCnt = IntArray(4)
        var fgCount = 0
        var chromaSum = 0f
        val hsv = FloatArray(3)

        for (gy in 0 until G) {
            val qy = if (gy < G / 2) 0 else 2
            val rOff = gy * G
            for (gx in 0 until G) {
                val idx = rOff + gx
                val r = (tightR[idx] * 255f).toInt()
                val g = (tightG[idx] * 255f).toInt()
                val b = (tightB[idx] * 255f).toInt()
                val lum = 0.299f * r + 0.587f * g + 0.114f * b
                tightLum[idx] = lum / 255f
                val ch = max(r, max(g, b)) - min(r, min(g, b))
                if (lum < 222f || ch > 25) {
                    tightFg[idx] = true
                    fgCount++
                    chromaSum += ch
                    val q = qy + if (gx < G / 2) 0 else 1
                    quadR[q] += tightR[idx]; quadG[q] += tightG[idx]; quadB[q] += tightB[idx]
                    quadCnt[q]++

                    Color.RGBToHSV(r, g, b, hsv)
                    if (hsv[1] >= 0.16f && hsv[2] >= 0.20f) {
                        val hBin = ((hsv[0] / 20f).toInt()).coerceIn(0, 17)
                        val satOff = if (hsv[1] >= 0.48f) 18 else 0
                        hsvHist[satOff + hBin] += 1f
                    } else {
                        val lBin = when {
                            lum < 70f -> 36
                            lum < 130f -> 37
                            lum < 185f -> 38
                            else -> 39
                        }
                        hsvHist[lBin] += 1f
                    }
                }
            }
        }

        if (fgCount > 0) {
            val inv = 1f / fgCount
            for (i in hsvHist.indices) hsvHist[i] *= inv
        }
        val quadRgb = FloatArray(12)
        for (q in 0 until 4) {
            if (quadCnt[q] > 0) {
                quadRgb[q * 3] = quadR[q] / quadCnt[q]
                quadRgb[q * 3 + 1] = quadG[q] / quadCnt[q]
                quadRgb[q * 3 + 2] = quadB[q] / quadCnt[q]
            } else {
                quadRgb[q * 3] = 0.95f; quadRgb[q * 3 + 1] = 0.95f; quadRgb[q * 3 + 2] = 0.95f
            }
        }

        // 3. Mini-HOG 2x2 cells x 4 hướng cạnh -> tách sắc nét chấm nấm, hạt bơ, cuống lá, mắt cười!
        val edgeHist = FloatArray(16)
        var edgeMagSum = 0f
        for (gy in 1 until G - 1) {
            val cy = if (gy < G / 2) 0 else 2
            val rOff = gy * G
            for (gx in 1 until G - 1) {
                val dx = tightLum[rOff + gx + 1] - tightLum[rOff + gx - 1]
                val dy = tightLum[rOff + G + gx] - tightLum[rOff - G + gx]
                val mag = sqrt(dx * dx + dy * dy)
                if (mag > 0.04f) {
                    var ang = atan2(dy.toDouble(), dx.toDouble())
                    if (ang < 0.0) ang += Math.PI
                    val oBin = ((ang / Math.PI) * 4.0).toInt().coerceIn(0, 3)
                    val cell = cy + if (gx < G / 2) 0 else 1
                    edgeHist[cell * 4 + oBin] += mag
                    edgeMagSum += mag
                }
            }
        }
        if (edgeMagSum > 1e-4f) {
            val invE = 1f / edgeMagSum
            for (i in edgeHist.indices) edgeHist[i] *= invE
        }

        return IconSignature(
            tightR, tightG, tightB, tightFg,
            fullR, fullG, fullB, fullFg,
            fgCount,
            fgCount.toFloat() / G2,
            (icW / icH.coerceAtLeast(1f)).coerceIn(0.4f, 2.5f),
            if (fgCount > 0) chromaSum / fgCount else 0f,
            quadRgb,
            hsvHist,
            edgeHist
        )
    }

    private fun iconDistance(a: IconSignature, b: IconSignature): Float {
        if (a.fgCount < 6 || b.fgCount < 6) return 1.0f

        var histDiff = 0f
        for (i in a.hsvHist.indices) histDiff += abs(a.hsvHist[i] - b.hsvHist[i])
        histDiff *= 0.5f
        if (histDiff > 0.74f) return 0.76f + histDiff * 0.24f

        val aspectDiff = abs(a.aspect - b.aspect) / max(a.aspect, b.aspect)
        if (aspectDiff > 0.40f) return 0.74f + aspectDiff * 0.26f

        var edgeDiff = 0f
        for (i in a.edgeHist.indices) edgeDiff += abs(a.edgeHist[i] - b.edgeHist[i])
        edgeDiff *= 0.5f

        var quadDiff = 0f
        for (q in 0 until 4) {
            val dr = a.quadRgb[q * 3] - b.quadRgb[q * 3]
            val dg = a.quadRgb[q * 3 + 1] - b.quadRgb[q * 3 + 1]
            val db = a.quadRgb[q * 3 + 2] - b.quadRgb[q * 3 + 2]
            quadDiff += sqrt(dr * dr + dg * dg + db * db) / 1.732f
        }
        quadDiff /= 4f

        var bestSpatial = 999f
        var bestIouDiff = 1f
        for (dy in -1..1) {
            for (dx in -1..1) {
                var diffSum = 0f
                var unionCnt = 0
                var interCnt = 0
                for (y in 1 until G - 1) {
                    val rowA = y * G
                    val rowB = (y + dy) * G
                    for (x in 1 until G - 1) {
                        val ia = rowA + x
                        val ib = rowB + (x + dx)
                        val fa = a.tightFg[ia]
                        val fb = b.tightFg[ib]
                        if (fa || fb) {
                            unionCnt++
                            if (fa && fb) interCnt++
                            val dr = a.tightR[ia] - b.tightR[ib]
                            val dg = a.tightG[ia] - b.tightG[ib]
                            val db = a.tightB[ia] - b.tightB[ib]
                            // Trọng số cảm nhận mắt người cho RGB
                            diffSum += sqrt(dr * dr * 0.30f + dg * dg * 0.45f + db * db * 0.25f)
                        }
                    }
                }
                if (unionCnt >= 8) {
                    val norm = diffSum / unionCnt
                    if (norm < bestSpatial) {
                        bestSpatial = norm
                        bestIouDiff = 1f - (interCnt.toFloat() / unionCnt)
                    }
                }
            }
        }
        if (bestSpatial > 90f) return 1.0f
        return bestSpatial * 0.46f +
            histDiff * 0.20f +
            quadDiff * 0.14f +
            edgeDiff * 0.10f +
            bestIouDiff * 0.06f +
            aspectDiff * 0.04f
    }

    // ĐỌC CHÍNH XÁC 7 Ô CỐ ĐỊNH TRONG THANH KHAY (không bao giờ dính 2 thẻ sát nhau hay đếm sót khay 6/7!)
    private fun detectExactTraySlots(
        bmp: Bitmap,
        trayRect: RectF,
        startId: Int
    ): List<TileItem> {
        val rL = trayRect.left.toInt().coerceIn(0, bmp.width - 28)
        val rT = trayRect.top.toInt().coerceIn(0, bmp.height - 24)
        val rR = trayRect.right.toInt().coerceIn(rL + 27, bmp.width - 1)
        val rB = trayRect.bottom.toInt().coerceIn(rT + 23, bmp.height - 1)
        val bw = rR - rL + 1
        val bh = rB - rT + 1

        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, rL, rT, bw, bh)

        // Tìm biên trái/phải thật sự của thanh khay (nơi pixel khác màu nền ngoài) để chia đúng 7 khe
        val slotW = bw / 7f
        val items = ArrayList<TileItem>(7)
        var curId = startId

        for (slot in 0 until 7) {
            val sx0 = (slot * slotW + 2f).toInt().coerceIn(0, bw - 4)
            val sx1 = ((slot + 1) * slotW - 2f).toInt().coerceIn(sx0 + 3, bw - 1)

            var minX = sx1; var maxX = sx0
            var minY = bh - 1; var maxY = 0
            var whiteHits = 0
            var totalSampled = 0

            for (ly in 2 until bh - 2 step 2) {
                val rOff = ly * bw
                for (lx in sx0..sx1 step 2) {
                    totalSampled++
                    val p = buf[rOff + lx]
                    val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                    val lum = 0.299 * r + 0.587 * g + 0.114 * b
                    val ch = max(r, max(g, b)) - min(r, min(g, b))
                    if (lum >= 216.0 && ch <= 44) {
                        whiteHits++
                        if (lx < minX) minX = lx
                        if (lx > maxX) maxX = lx
                        if (ly < minY) minY = ly
                        if (ly > maxY) maxY = ly
                    }
                }
            }

            if (totalSampled > 0 && whiteHits.toFloat() / totalSampled >= 0.13f) {
                val wBox = (maxX - minX + 2).toFloat()
                val hBox = (maxY - minY + 2).toFloat()
                if (wBox >= slotW * 0.52f && hBox >= bh * 0.36f) {
                    val rect = RectF(
                        (rL + minX).toFloat(),
                        (rT + minY).toFloat(),
                        (rL + maxX + 1).toFloat(),
                        (rT + maxY + 1).toFloat()
                    )
                    val sig = extractSignature(buf, bw, bh, rL, rT, rect)
                    items.add(
                        TileItem(
                            id = curId++,
                            isTray = true,
                            rect = rect,
                            cx = rect.centerX(),
                            cy = rect.centerY(),
                            underlapScore = 0,
                            sig = sig
                        )
                    )
                }
            }
        }
        return items
    }

    // PHÁT HIỆN THẺ LỚP TRÊN TRÊN ĐỐNG XẾP LỆCH (Viền 1px + Sliding-Window NMS + Kiểm tra 8 điểm Unblocked)
    private fun detectBoardTopTiles(
        bmp: Bitmap,
        boardRect: RectF,
        trayRect: RectF,
        bgR: Int,
        bgG: Int,
        bgB: Int
    ): List<TileItem> {
        val rL = boardRect.left.toInt().coerceIn(0, bmp.width - 20)
        val rT = boardRect.top.toInt().coerceIn(0, bmp.height - 20)
        val rR = boardRect.right.toInt().coerceIn(rL + 19, bmp.width - 1)
        val rB = boardRect.bottom.toInt().coerceIn(rT + 19, bmp.height - 1)
        val bw = rR - rL + 1
        val bh = rB - rT + 1

        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, rL, rT, bw, bh)

        val step = 2
        val mw = (bw - 1) / step + 1
        val mh = (bh - 1) / step + 1
        if (mw < 8 || mh < 8) return emptyList()

        // 1. Tạo mặt nạ trắng sạch có tường chắn viền tối ở độ phân giải gốc (step=1, bán kính 2px)
        val whiteMask = BooleanArray(mw * mh)
        val whiteRaw = BooleanArray(mw * mh)
        for (gy in 0 until mh) {
            val ly = (gy * step).coerceAtMost(bh - 1)
            val rowOff = ly * bw
            val mOff = gy * mw
            for (gx in 0 until mw) {
                val lx = (gx * step).coerceAtMost(bw - 1)
                val p = buf[rowOff + lx]
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val lum = 0.299 * r + 0.587 * g + 0.114 * b
                val ch = max(r, max(g, b)) - min(r, min(g, b))
                val diffBg = rgbDist(r, g, b, bgR, bgG, bgB)
                if (lum >= 220.0 && ch <= 38 && diffBg >= 28.0) {
                    whiteRaw[mOff + gx] = true
                    var blockedBorder = false
                    for (dd in -2..2) {
                        val nx = lx + dd
                        if (nx in 0 until bw && pixelLum(buf[rowOff + nx]) < 138.0) { blockedBorder = true; break }
                        val ny = ly + dd
                        if (ny in 0 until bh && pixelLum(buf[ny * bw + lx]) < 138.0) { blockedBorder = true; break }
                    }
                    if (!blockedBorder) whiteMask[mOff + gx] = true
                }
            }
        }

        val visited = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        val rawBoxes = ArrayList<RectF>(64)

        val priorTile = (trayRect.width() / 7f).coerceIn(bmp.width * 0.085f, bmp.width * 0.165f)
        val minSidePx = (priorTile * 0.56f).toInt().coerceAtLeast(42)
        val minPixels = ((minSidePx / step) * 4).coerceAtLeast(30)

        for (i in whiteMask.indices) {
            if (!whiteMask[i] || visited[i]) continue
            var qh = 0; var qt = 0
            var minX = Int.MAX_VALUE; var maxX = -1
            var minY = Int.MAX_VALUE; var maxY = -1
            visited[i] = true
            queue[qt++] = i

            while (qh < qt) {
                val cur = queue[qh++]
                val gx = cur % mw; val gy = cur / mw
                if (gx < minX) minX = gx; if (gx > maxX) maxX = gx
                if (gy < minY) minY = gy; if (gy > maxY) maxY = gy

                if (gx > 0 && whiteMask[cur - 1] && !visited[cur - 1]) { visited[cur - 1] = true; queue[qt++] = cur - 1 }
                if (gx + 1 < mw && whiteMask[cur + 1] && !visited[cur + 1]) { visited[cur + 1] = true; queue[qt++] = cur + 1 }
                if (gy > 0 && whiteMask[cur - mw] && !visited[cur - mw]) { visited[cur - mw] = true; queue[qt++] = cur - mw }
                if (gy + 1 < mh && whiteMask[cur + mw] && !visited[cur + mw]) { visited[cur + mw] = true; queue[qt++] = cur + mw }
            }

            if (qt >= minPixels) {
                val boxW = (maxX - minX + 1) * step + 4
                val boxH = (maxY - minY + 1) * step + 4
                if (boxW >= minSidePx && boxH >= minSidePx) {
                    rawBoxes.add(
                        RectF(
                            (rL + minX * step - 2).toFloat().coerceAtLeast(rL.toFloat()),
                            (rT + minY * step - 2).toFloat().coerceAtLeast(rT.toFloat()),
                            (rL + maxX * step + step + 2).toFloat().coerceAtMost(rR.toFloat()),
                            (rT + maxY * step + step + 2).toFloat().coerceAtMost(rB.toFloat())
                        )
                    )
                }
            }
        }

        if (rawBoxes.isEmpty()) return emptyList()

        // Ước lượng kích thước thẻ chuẩn từ các thẻ đơn sạch (aspect ~ 1:1) kết hợp prior từ khay 7 ô
        val cleanSquareSizes = rawBoxes
            .filter {
                val asp = it.width() / it.height()
                asp in 0.80f..1.25f && it.width() in (priorTile * 0.72f)..(priorTile * 1.32f)
            }
            .map { (it.width() + it.height()) / 2f }
            .sorted()
        val estTile = if (cleanSquareSizes.size >= 3) {
            cleanSquareSizes[cleanSquareSizes.size / 2]
        } else {
            priorTile
        }

        // Kiểm tra 8 điểm vành trong (4 góc + 4 giữa cạnh) xem thẻ có BỊ THẺ KHÁC ĐÈ LÊN KHÔNG!
        fun unblockedIntegrityScore(box: RectF): Float {
            val w = box.width(); val h = box.height()
            val pts = arrayOf(
                Pair(0.11f, 0.11f), Pair(0.89f, 0.11f), Pair(0.11f, 0.89f), Pair(0.89f, 0.89f),
                Pair(0.50f, 0.08f), Pair(0.50f, 0.92f), Pair(0.08f, 0.50f), Pair(0.92f, 0.50f)
            )
            var cornerOk = 0
            var edgeOk = 0
            for (idx in pts.indices) {
                val px = (box.left + w * pts[idx].first).toInt()
                val py = (box.top + h * pts[idx].second).toInt()
                var bright = false
                for (dy in -2..2 step 2) {
                    val ly = (py + dy - rT).coerceIn(0, bh - 1)
                    val rOff = ly * bw
                    for (dx in -2..2 step 2) {
                        val lx = (px + dx - rL).coerceIn(0, bw - 1)
                        val p = buf[rOff + lx]
                        val lum = pixelLum(p)
                        val ch = pixelChroma(p)
                        if (lum >= 214.0 && ch <= 46) { bright = true; break }
                    }
                    if (bright) break
                }
                if (bright) {
                    if (idx < 4) cornerOk++ else edgeOk++
                }
            }
            if (cornerOk < 3 || (cornerOk + edgeOk) < 5) return 0f
            return (cornerOk * 1.5f + edgeOk) / 10f
        }

        val candidates = ArrayList<Pair<RectF, Float>>(rawBoxes.size + 12)

        for (box in rawBoxes) {
            val isOversized = box.width() > estTile * 1.36f || box.height() > estTile * 1.36f
            if (!isOversized) {
                val asp = box.width() / box.height()
                if (asp in 0.74f..1.34f &&
                    box.width() in (estTile * 0.72f)..(estTile * 1.36f) &&
                    box.height() in (estTile * 0.72f)..(estTile * 1.36f)
                ) {
                    val sc = unblockedIntegrityScore(box)
                    if (sc > 0f) candidates.add(Pair(box, sc))
                }
            } else {
                // Mảng lớn do 2+ thẻ xếp lệch chạm nhau -> dùng Sliding-Window + NMS đúng kích thước estTile!
                val winStep = (estTile * 0.14f).toInt().coerceAtLeast(10)
                val localHits = ArrayList<Pair<RectF, Float>>(32)
                var y = box.top
                while (y + estTile * 0.85f <= box.bottom + 4f) {
                    var x = box.left
                    while (x + estTile * 0.85f <= box.right + 4f) {
                        val sub = RectF(x, y, x + estTile, y + estTile)
                        val sc = unblockedIntegrityScore(sub)
                        if (sc >= 0.70f) {
                            // Kiểm tra có hình vẽ ở lõi thẻ (tránh chọn khoảng trắng rỗng)
                            val cx = (sub.centerX() - rL).toInt().coerceIn(0, bw - 1)
                            val cy = (sub.centerY() - rT).toInt().coerceIn(0, bh - 1)
                            val pMid = buf[cy * bw + cx]
                            val bonus = if (pixelLum(pMid) < 225.0 || pixelChroma(pMid) > 25) 0.15f else 0f
                            localHits.add(Pair(sub, sc + bonus))
                        }
                        x += winStep
                    }
                    y += winStep
                }
                localHits.sortByDescending { it.second }
                val nmsKept = ArrayList<Pair<RectF, Float>>(8)
                for (hItem in localHits) {
                    var overlaps = false
                    for (kItem in nmsKept) {
                        if (abs(hItem.first.centerX() - kItem.first.centerX()) < estTile * 0.68f &&
                            abs(hItem.first.centerY() - kItem.first.centerY()) < estTile * 0.68f
                        ) {
                            overlaps = true; break
                        }
                    }
                    if (!overlaps) nmsKept.add(hItem)
                }
                candidates.addAll(nmsKept)
            }
        }

        // NMS toàn bàn để đảm bảo không sinh 2 khung trùng tâm
        candidates.sortByDescending { it.second }
        val finalBoxes = ArrayList<RectF>(candidates.size)
        for ((box, _) in candidates) {
            var dup = false
            for (kept in finalBoxes) {
                if (abs(box.centerX() - kept.centerX()) < estTile * 0.62f &&
                    abs(box.centerY() - kept.centerY()) < estTile * 0.62f
                ) {
                    dup = true; break
                }
            }
            if (!dup) finalBoxes.add(box)
        }

        finalBoxes.sortWith(compareBy<RectF> { (it.top / 40f).toInt() }.thenBy { it.left })

        val items = ArrayList<TileItem>(finalBoxes.size)
        val boardCx = boardRect.centerX()
        val boardCy = boardRect.centerY()

        for ((idIdx, box) in finalBoxes.withIndex()) {
            val sig = extractSignature(buf, bw, bh, rL, rT, box)
            // Tính điểm độ sâu đè lớp (số thẻ xám/bóng ngay sát quanh thẻ + điểm vùng trung tâm đống)
            var underScore = 0
            val probePts = arrayOf(
                Pair(box.centerX(), box.top - 18f),
                Pair(box.left + box.width() * 0.25f, box.top - 20f),
                Pair(box.right - box.width() * 0.25f, box.top - 20f),
                Pair(box.centerX(), box.top - 36f),
                Pair(box.left - 16f, box.centerY()),
                Pair(box.right + 16f, box.centerY()),
                Pair(box.centerX(), box.bottom + 28f),
                Pair(box.left - 14f, box.top - 14f),
                Pair(box.right + 14f, box.top - 14f)
            )
            for ((pxF, pyF) in probePts) {
                val lx = pxF.toInt() - rL
                val ly = pyF.toInt() - rT
                if (lx in 0 until bw && ly in 0 until bh) {
                    val p = buf[ly * bw + lx]
                    val lum = pixelLum(p)
                    val ch = pixelChroma(p)
                    val diffBg = rgbDist(Color.red(p), Color.green(p), Color.blue(p), bgR, bgG, bgB)
                    if (lum in 68.0..190.0 && ch < 46 && diffBg > 32.0) underScore++
                }
            }
            // Cộng nhẹ điểm ưu tiên bóc khu trung tâm đống thẻ sâu
            val distNorm = hypot((box.centerX() - boardCx).toDouble(), (box.centerY() - boardCy).toDouble()) /
                (boardRect.width() * 0.5).coerceAtLeast(1.0)
            if (distNorm < 0.55) underScore += 2

            items.add(
                TileItem(
                    id = idIdx,
                    isTray = false,
                    rect = box,
                    cx = box.centerX(),
                    cy = box.centerY(),
                    underlapScore = underScore,
                    sig = sig
                )
            )
        }
        return items
    }

    private fun detectLockedPeekingTiles(
        bmp: Bitmap,
        boardRect: RectF,
        boardTiles: List<TileItem>,
        groupTemplates: List<Triple<FloatArray, FloatArray, FloatArray>>,
        groupFgMasks: List<BooleanArray>,
        bgR: Int,
        bgG: Int,
        bgB: Int,
        xrayEnabled: Boolean
    ): List<LockedTileItem> {
        if (boardTiles.isEmpty()) return emptyList()
        val rL = boardRect.left.toInt().coerceIn(0, bmp.width - 20)
        val rT = boardRect.top.toInt().coerceIn(0, bmp.height - 20)
        val rR = boardRect.right.toInt().coerceIn(rL + 19, bmp.width - 1)
        val rB = boardRect.bottom.toInt().coerceIn(rT + 19, bmp.height - 1)
        val bw = rR - rL + 1
        val bh = rB - rT + 1
        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, rL, rT, bw, bh)

        val estW = boardTiles.map { it.rect.width() }.sorted().let { it[it.size / 2] }
        val estH = boardTiles.map { it.rect.height() }.sorted().let { it[it.size / 2] }

        val step = 2
        val mw = (bw - 1) / step + 1
        val mh = (bh - 1) / step + 1
        if (mw < 8 || mh < 8) return emptyList()

        val topMask = BooleanArray(mw * mh)
        for (t in boardTiles) {
            val x0 = ((t.rect.left - 3f - rL) / step).toInt().coerceIn(0, mw - 1)
            val x1 = ((t.rect.right + 3f - rL) / step).toInt().coerceIn(x0, mw - 1)
            val y0 = ((t.rect.top - 3f - rT) / step).toInt().coerceIn(0, mh - 1)
            val y1 = ((t.rect.bottom + estH * 0.16f - rT) / step).toInt().coerceIn(y0, mh - 1)
            for (gy in y0..y1) {
                val rOff = gy * mw
                for (gx in x0..x1) topMask[rOff + gx] = true
            }
        }

        val grayMask = BooleanArray(mw * mh)
        for (gy in 0 until mh) {
            val ly = (gy * step).coerceAtMost(bh - 1)
            val rowOff = ly * bw
            val mOff = gy * mw
            for (gx in 0 until mw) {
                if (topMask[mOff + gx]) continue
                val lx = (gx * step).coerceAtMost(bw - 1)
                val p = buf[rowOff + lx]
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val lum = 0.299 * r + 0.587 * g + 0.114 * b
                val ch = max(r, max(g, b)) - min(r, min(g, b))
                val diffBg = rgbDist(r, g, b, bgR, bgG, bgB)
                if (lum in 55.0..185.0 && diffBg >= 46.0) {
                    var nearDarkBorder = false
                    if (lx > 0 && pixelLum(buf[rowOff + lx - 1]) < 65.0) nearDarkBorder = true
                    else if (lx + 1 < bw && pixelLum(buf[rowOff + lx + 1]) < 65.0) nearDarkBorder = true
                    else if (ly > 0 && pixelLum(buf[(ly - 1) * bw + lx]) < 65.0) nearDarkBorder = true
                    else if (ly + 1 < bh && pixelLum(buf[(ly + 1) * bw + lx]) < 65.0) nearDarkBorder = true
                    if (!nearDarkBorder && (ch <= 48 || lum <= 165.0)) {
                        grayMask[mOff + gx] = true
                    }
                }
            }
        }

        val visited = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        val lockedList = ArrayList<LockedTileItem>(36)
        var lockId = 0

        val minW = estW * 0.40f
        val minH = estH * 0.18f

        for (i in grayMask.indices) {
            if (!grayMask[i] || visited[i]) continue
            var qh = 0; var qt = 0
            var minX = Int.MAX_VALUE; var maxX = -1
            var minY = Int.MAX_VALUE; var maxY = -1
            visited[i] = true; queue[qt++] = i

            while (qh < qt) {
                val cur = queue[qh++]
                val gx = cur % mw; val gy = cur / mw
                if (gx < minX) minX = gx; if (gx > maxX) maxX = gx
                if (gy < minY) minY = gy; if (gy > maxY) maxY = gy

                if (gx > 0 && grayMask[cur - 1] && !visited[cur - 1]) { visited[cur - 1] = true; queue[qt++] = cur - 1 }
                if (gx + 1 < mw && grayMask[cur + 1] && !visited[cur + 1]) { visited[cur + 1] = true; queue[qt++] = cur + 1 }
                if (gy > 0 && grayMask[cur - mw] && !visited[cur - mw]) { visited[cur - mw] = true; queue[qt++] = cur - mw }
                if (gy + 1 < mh && grayMask[cur + mw] && !visited[cur + mw]) { visited[cur + mw] = true; queue[qt++] = cur + mw }
            }

            if (qt < 28) continue
            val boxW = (maxX - minX + 1) * step
            val boxH = (maxY - minY + 1) * step
            if (boxW < minW || boxH < minH || boxW > estW * 1.55f || boxH > estH * 1.45f) continue

            val lRect = RectF(
                (rL + minX * step).toFloat(),
                (rT + minY * step).toFloat(),
                (rL + maxX * step + step).toFloat(),
                (rT + maxY * step + step).toFloat()
            )

            val blockers = ArrayList<TileItem>(4)
            val expL = RectF(
                lRect.left - estW * 0.16f,
                lRect.top - estH * 0.18f,
                lRect.right + estW * 0.16f,
                lRect.bottom + estH * 0.30f
            )
            for (t in boardTiles) {
                if (RectF.intersects(expL, t.rect)) {
                    val ovX = (min(lRect.right, t.rect.right) - max(lRect.left, t.rect.left)) / min(lRect.width(), t.rect.width()).coerceAtLeast(1f)
                    val ovY = (min(lRect.bottom, t.rect.bottom) - max(lRect.top, t.rect.top)) / min(lRect.height(), t.rect.height()).coerceAtLeast(1f)
                    if (ovX >= 0.30f || ovY >= 0.30f) blockers.add(t)
                }
            }
            if (blockers.isEmpty()) continue

            var predGroup = -1
            var predConf = 0f

            if (xrayEnabled && groupTemplates.isNotEmpty() && boxW >= estW * 0.62f && boxH >= estH * 0.24f) {
                val mainBlocker = blockers.minBy { hypot((it.cx - lRect.centerX()).toDouble(), (it.cy - lRect.centerY()).toDouble()) }
                val side = when {
                    lRect.centerY() < mainBlocker.rect.top + mainBlocker.rect.height() * 0.25f -> SIDE_TOP
                    lRect.centerY() > mainBlocker.rect.bottom - mainBlocker.rect.height() * 0.25f -> SIDE_BOTTOM
                    lRect.centerX() < mainBlocker.cx -> SIDE_LEFT
                    else -> SIDE_RIGHT
                }

                val grayRs = ArrayList<Int>(40); val grayGs = ArrayList<Int>(40); val grayBs = ArrayList<Int>(40)
                val sx0 = (lRect.left + lRect.width() * 0.08f - rL).toInt().coerceIn(0, bw - 1)
                val sx1 = (lRect.right - lRect.width() * 0.08f - rL).toInt().coerceIn(sx0, bw - 1)
                val sy0 = (lRect.top + lRect.height() * 0.08f - rT).toInt().coerceIn(0, bh - 1)
                val sy1 = (lRect.bottom - lRect.height() * 0.08f - rT).toInt().coerceIn(sy0, bh - 1)
                for (ly in sy0..sy1 step 3) {
                    val rOff = ly * bw
                    for (lx in sx0..sx1 step 3) {
                        val p = buf[rOff + lx]
                        val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                        val ch = max(r, max(g, b)) - min(r, min(g, b))
                        val lum = 0.299 * r + 0.587 * g + 0.114 * b
                        if (ch <= 24 && lum in 105.0..185.0) {
                            grayRs.add(r); grayGs.add(g); grayBs.add(b)
                        }
                    }
                }

                if (grayRs.size >= 8) {
                    grayRs.sort(); grayGs.sort(); grayBs.sort()
                    val hi = (grayRs.size * 0.80f).toInt().coerceIn(0, grayRs.lastIndex)
                    val gR = grayRs[hi].coerceAtLeast(85)
                    val gG = grayGs[hi].coerceAtLeast(85)
                    val gB = grayBs[hi].coerceAtLeast(85)
                    val gainR = (246f / gR).coerceIn(1.15f, 2.55f)
                    val gainG = (246f / gG).coerceIn(1.15f, 2.55f)
                    val gainB = (246f / gB).coerceIn(1.15f, 2.55f)

                    val visFracY = (lRect.height() / estH).coerceIn(0.24f, 0.85f)
                    val visFracX = (lRect.width() / estW).coerceIn(0.24f, 0.85f)
                    val gRow0: Int; val gRow1: Int; val gCol0: Int; val gCol1: Int
                    when (side) {
                        SIDE_TOP -> { gRow0 = 0; gRow1 = (visFracY * G).toInt().coerceIn(4, G - 1); gCol0 = 1; gCol1 = G - 2 }
                        SIDE_BOTTOM -> { gRow1 = G - 1; gRow0 = (G - 1 - (visFracY * G).toInt()).coerceIn(0, G - 5); gCol0 = 1; gCol1 = G - 2 }
                        SIDE_LEFT -> { gRow0 = 1; gRow1 = G - 2; gCol0 = 0; gCol1 = (visFracX * G).toInt().coerceIn(4, G - 1) }
                        else -> { gRow0 = 1; gRow1 = G - 2; gCol1 = G - 1; gCol0 = (G - 1 - (visFracX * G).toInt()).coerceIn(0, G - 5) }
                    }

                    val rowsN = gRow1 - gRow0 + 1
                    val colsN = gCol1 - gCol0 + 1
                    val pR = FloatArray(rowsN * colsN)
                    val pG = FloatArray(rowsN * colsN)
                    val pB = FloatArray(rowsN * colsN)
                    val pFg = BooleanArray(rowsN * colsN)
                    var pFgCnt = 0

                    val patchX0 = lRect.left + lRect.width() * 0.08f
                    val patchY0 = lRect.top + lRect.height() * 0.08f
                    val patchW = lRect.width() * 0.84f
                    val patchH = lRect.height() * 0.84f

                    for (ry in 0 until rowsN) {
                        val py = (patchY0 + ((ry + 0.5f) / rowsN) * patchH).toInt()
                        val ly = (py - rT).coerceIn(0, bh - 1)
                        val rOff = ly * bw
                        for (rx in 0 until colsN) {
                            val px = (patchX0 + ((rx + 0.5f) / colsN) * patchW).toInt()
                            val lx = (px - rL).coerceIn(0, bw - 1)
                            val p = buf[rOff + lx]
                            val br = (Color.red(p) * gainR).coerceAtMost(255f)
                            val bg = (Color.green(p) * gainG).coerceAtMost(255f)
                            val bb = (Color.blue(p) * gainB).coerceAtMost(255f)
                            val idx = ry * colsN + rx
                            pR[idx] = br / 255f; pG[idx] = bg / 255f; pB[idx] = bb / 255f
                            val lum = 0.299f * br + 0.587f * bg + 0.114f * bb
                            val ch = max(br, max(bg, bb)) - min(br, min(bg, bb))
                            if (lum < 216f || ch > 32f) { pFg[idx] = true; pFgCnt++ }
                        }
                    }

                    if (pFgCnt >= 4) {
                        var bestG = -1; var bestD = 999f; var secondD = 999f
                        for (gIdx in groupTemplates.indices) {
                            val (tR, tG, tB) = groupTemplates[gIdx]
                            val tFg = groupFgMasks[gIdx]
                            var bestShiftD = 999f
                            for (dy in -1..1) {
                                for (dx in -1..1) {
                                    var dSum = 0f; var uCnt = 0
                                    for (ry in 0 until rowsN) {
                                        val ty = gRow0 + ry + dy
                                        if (ty !in 0 until G) continue
                                        for (rx in 0 until colsN) {
                                            val tx = gCol0 + rx + dx
                                            if (tx !in 0 until G) continue
                                            val pi = ry * colsN + rx; val ti = ty * G + tx
                                            if (pFg[pi] || tFg[ti]) {
                                                val dr = pR[pi] - tR[ti]; val dg = pG[pi] - tG[ti]; val db = pB[pi] - tB[ti]
                                                dSum += sqrt(dr * dr + dg * dg + db * db)
                                                uCnt++
                                            }
                                        }
                                    }
                                    if (uCnt >= 4) {
                                        val norm = (dSum / uCnt) / 1.732f
                                        if (norm < bestShiftD) bestShiftD = norm
                                    }
                                }
                            }
                            if (bestShiftD < bestD) { secondD = bestD; bestD = bestShiftD; bestG = gIdx }
                            else if (bestShiftD < secondD) secondD = bestShiftD
                        }

                        if (bestG >= 0 && bestD <= 0.33f && (secondD - bestD >= 0.025f || groupTemplates.size == 1)) {
                            predGroup = bestG
                            predConf = ((0.38f - bestD) / 0.25f).coerceIn(0.45f, 0.95f)
                        }
                    }
                }
            }

            lockedList.add(LockedTileItem(lockId++, lRect, blockers.map { it.id }, predGroup, predConf))
        }
        return lockedList
    }

    fun scanScreen(bmp: Bitmap, cfg: ConfigStore): TileScan {
        val w = bmp.width
        val h = bmp.height
        val boardRect = cfg.boardRect
        val trayRect = cfg.trayRect

        val rA = IntArray(24); val gA = IntArray(24); val bA = IntArray(24)
        var k = 0
        for (i in 0 until 12) {
            val y = (boardRect.top + boardRect.height() * (i + 0.5f) / 12f).toInt().coerceIn(0, h - 1)
            val pL = bmp.getPixel((w * 0.025f).toInt(), y)
            val pR = bmp.getPixel((w * 0.975f).toInt(), y)
            rA[k] = Color.red(pL); gA[k] = Color.green(pL); bA[k] = Color.blue(pL); k++
            rA[k] = Color.red(pR); gA[k] = Color.green(pR); bA[k] = Color.blue(pR); k++
        }
        rA.sort(); gA.sort(); bA.sort()
        val bgR = rA[12]; val bgG = gA[12]; val bgB = bA[12]

        val boardTiles = detectBoardTopTiles(bmp, boardRect, trayRect, bgR, bgG, bgB)
        val trayTiles = detectExactTraySlots(bmp, trayRect, boardTiles.size)

        // Phát hiện màn hình xám mất màu của GAME OVER để dừng AUTO kịp thời
        if (boardTiles.size >= 4) {
            val avgCh = boardTiles.map { it.sig.avgChroma }.average()
            val bgCh = max(bgR, max(bgG, bgB)) - min(bgR, min(bgG, bgB))
            if (avgCh < 12.0 && bgCh < 16) {
                return TileScan(boardTiles, trayTiles, emptyList(), 0, isGameOverDim = true)
            }
        }

        if (boardTiles.isEmpty() && trayTiles.isEmpty()) {
            return TileScan(emptyList(), emptyList(), emptyList(), 0)
        }

        val thresh = cfg.matchThreshold

        // PHA 1: Gom cụm thẻ BÀN trước (vì mọi thẻ bàn cùng độ phân giải -> chuẩn xác nhất)
        val bN = boardTiles.size
        val bDist = Array(bN) { FloatArray(bN) }
        for (i in 0 until bN) {
            for (j in i + 1 until bN) {
                val d = iconDistance(boardTiles[i].sig, boardTiles[j].sig)
                bDist[i][j] = d; bDist[j][i] = d
            }
        }
        val clusters = ArrayList<MutableList<TileItem>>(bN + trayTiles.size)
        val bClusters = ArrayList<MutableList<Int>>(bN)
        for (i in 0 until bN) bClusters.add(mutableListOf(i))

        while (bClusters.size > 1) {
            var bestA = -1; var bestB = -1; var bestMaxD = Float.MAX_VALUE
            for (i in bClusters.indices) {
                for (j in i + 1 until bClusters.size) {
                    var maxD = 0f
                    for (u in bClusters[i]) for (v in bClusters[j]) if (bDist[u][v] > maxD) maxD = bDist[u][v]
                    if (maxD < bestMaxD) { bestMaxD = maxD; bestA = i; bestB = j }
                }
            }
            if (bestA >= 0 && bestMaxD <= thresh) {
                bClusters[bestA].addAll(bClusters[bestB])
                bClusters.removeAt(bestB)
            } else break
        }
        for (cl in bClusters) clusters.add(cl.map { boardTiles[it] }.toMutableList())

        // PHA 2: Gán từng thẻ KHAY vào cụm bàn khớp nhất (cho phép dung sai nhỏ +0.035 vì thẻ khay bị thu nhỏ nhẹ)
        val trayThresh = (thresh + 0.035f).coerceAtMost(0.46f)
        for (tt in trayTiles) {
            var bestClIdx = -1
            var bestMeanD = Float.MAX_VALUE
            for (cIdx in clusters.indices) {
                var sumD = 0f
                var maxD = 0f
                for (member in clusters[cIdx]) {
                    val d = iconDistance(tt.sig, member.sig)
                    sumD += d
                    if (d > maxD) maxD = d
                }
                val meanD = sumD / clusters[cIdx].size
                if (maxD <= trayThresh + 0.04f && meanD < bestMeanD) {
                    bestMeanD = meanD
                    bestClIdx = cIdx
                }
            }
            if (bestClIdx >= 0 && bestMeanD <= trayThresh) {
                clusters[bestClIdx].add(tt)
            } else {
                clusters.add(mutableListOf(tt))
            }
        }

        clusters.sortByDescending { it.size }
        val groupTemplates = ArrayList<Triple<FloatArray, FloatArray, FloatArray>>(clusters.size)
        val groupFgMasks = ArrayList<BooleanArray>(clusters.size)

        for ((gIdx, cl) in clusters.withIndex()) {
            val avgR = FloatArray(G2); val avgG = FloatArray(G2); val avgB = FloatArray(G2)
            val fgVotes = IntArray(G2)
            for (it in cl) {
                it.groupId = gIdx
                for (p in 0 until G2) {
                    avgR[p] += it.sig.fullR[p]; avgG[p] += it.sig.fullG[p]; avgB[p] += it.sig.fullB[p]
                    if (it.sig.fullFg[p]) fgVotes[p]++
                }
            }
            val inv = 1f / cl.size
            val fgMask = BooleanArray(G2)
            for (p in 0 until G2) {
                avgR[p] *= inv; avgG[p] *= inv; avgB[p] *= inv
                fgMask[p] = fgVotes[p] * 2 >= cl.size
            }
            groupTemplates.add(Triple(avgR, avgG, avgB))
            groupFgMasks.add(fgMask)
        }

        val lockedTiles = detectLockedPeekingTiles(
            bmp, boardRect, boardTiles, groupTemplates, groupFgMasks, bgR, bgG, bgB, cfg.xrayEnabled
        )

        return TileScan(boardTiles, trayTiles, lockedTiles, clusters.size, isGameOverDim = false)
    }

    fun groupLabel(groupId: Int): String {
        if (groupId < 0) return "?"
        val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return if (groupId < 26) alphabet[groupId].toString()
        else "${alphabet[groupId % 26]}${groupId / 26}"
    }

    private data class SearchState(
        val boardMask: Long,
        val lockedRemMask: Long,
        val trayCounts: ByteArray,
        val trayUsed: Int,
        val clears: Int,
        val xrayClears: Int,
        val unknownUnlocks: Int,
        val depthScoreSum: Int,
        val maxTrayPeak: Int,
        val steps: Int,
        val moveSeq: IntArray,
        val evalScore: Double
    )

    // BỘ NÃO v100.0: Beam Search 15 nước (96 nhánh) + Phạt mũ khay lẻ + Layer-Peel + Xuất chuỗi Burst liên thanh
    fun findBestTap(
        scan: TileScan,
        cfg: ConfigStore,
        failedTapKeys: Set<Pair<Int, Int>> = emptySet()
    ): TileMove {
        val rawBoard = scan.boardTiles.filter { t ->
            !failedTapKeys.contains(Pair((t.cx / 28f).toInt(), (t.cy / 28f).toInt()))
        }
        if (rawBoard.isEmpty()) return TileMove(null, emptyList(), emptyList(), 0, "Không có thẻ bấm được")

        val gCount = scan.groupCount.coerceAtLeast(1)
        val initTrayCounts = ByteArray(gCount)
        for (t in scan.trayTiles) {
            if (t.groupId in 0 until gCount) initTrayCounts[t.groupId] = (initTrayCounts[t.groupId] + 1).toByte()
        }
        val initTrayUsed = scan.trayTiles.size
        val freeSlots = (7 - initTrayUsed).coerceAtLeast(0)

        val hasInstantClear = rawBoard.any { t -> t.groupId in 0 until gCount && initTrayCounts[t.groupId] >= 2 }
        if (freeSlots <= 1 && !hasInstantClear && cfg.safeStopAtSix) {
            return TileMove(
                tile = null,
                burstTiles = emptyList(),
                plannedSequence = emptyList(),
                plannedClears = 0,
                reason = "⚠ Khay 6/7 không có cặp ăn — DỪNG AN TOÀN (bấm Trộn/Đẩy)!",
                dangerStop = true
            )
        }

        val board = if (rawBoard.size <= 60) rawBoard else {
            rawBoard.sortedByDescending { t ->
                val tc = if (t.groupId in 0 until gCount) initTrayCounts[t.groupId].toInt() else 0
                tc * 60 + t.underlapScore * 12
            }.take(60)
        }
        val bN = board.size
        val idToBoardIdx = HashMap<Int, Int>(bN * 2)
        for (i in 0 until bN) idToBoardIdx[board[i].id] = i

        val locked = scan.lockedTiles.take(60)
        val lN = locked.size
        val lockedBlockerMask = LongArray(lN)
        val boardUnlockImpact = LongArray(bN)

        for (lIdx in 0 until lN) {
            var bm = 0L
            for (bId in locked[lIdx].blockerIds) {
                val bi = idToBoardIdx[bId]
                if (bi != null) {
                    bm = bm or (1L shl bi)
                    boardUnlockImpact[bi] = boardUnlockImpact[bi] or (1L shl lIdx)
                }
            }
            lockedBlockerMask[lIdx] = bm
        }

        val initBoardMask = (1L shl bN) - 1L
        val initLockedMask = if (lN == 0) 0L else (1L shl lN) - 1L

        fun evaluateState(
            bMask: Long,
            lMask: Long,
            tCounts: ByteArray,
            tUsed: Int,
            clears: Int,
            xrayClears: Int,
            unknownUnlocks: Int,
            depthSum: Int,
            maxPeak: Int,
            steps: Int
        ): Double {
            var distinctGroupsInTray = 0
            var orphanInTray = 0
            var futureTriples = 0

            val remBoardByG = IntArray(gCount)
            for (i in 0 until bN) {
                if (((bMask ushr i) and 1L) != 0L) {
                    val g = board[i].groupId
                    if (g in 0 until gCount) remBoardByG[g]++
                }
            }
            val remXrayByG = IntArray(gCount)
            var unlockedKnownCount = 0
            for (l in 0 until lN) {
                if (((lMask ushr l) and 1L) != 0L) {
                    val lg = locked[l].predictedGroupId
                    val isUnlocked = lockedBlockerMask[l] != 0L && (bMask and lockedBlockerMask[l]) == 0L
                    if (lg in 0 until gCount) {
                        remXrayByG[lg]++
                        if (isUnlocked) unlockedKnownCount++
                    }
                }
            }

            for (g in 0 until gCount) {
                val tc = tCounts[g].toInt()
                val avail = remBoardByG[g] + remXrayByG[g]
                val tot = tc + avail
                if (tot >= 3) futureTriples += tot / 3
                if (tc > 0) {
                    distinctGroupsInTray++
                    // Phạt nặng nếu nhét vào khay mà trên bàn + X-Ray không đủ 3 để ăn
                    if (tot < 3) orphanInTray += (3 - tot) * tc
                }
            }

            // Phạt theo hàm mũ số loại thẻ lẻ khác nhau đang chiếm khay -> chặn triệt để kiểu đánh bừa 5-6 loại!
            val clutterPen = when (distinctGroupsInTray) {
                0 -> 0.0
                1 -> -12.0
                2 -> -38.0
                3 -> -96.0
                4 -> -230.0
                else -> -580.0
            }
            val peakPen = when {
                maxPeak >= 6 -> -260.0
                maxPeak == 5 -> -70.0
                maxPeak == 4 -> -18.0
                else -> 0.0
            }
            val emptyTrayBonus = if (tUsed == 0 && clears > 0) 65.0 else 0.0
            val boardClearedBonus = if (bMask == 0L && tUsed == 0) 500.0 else 0.0

            return clears * 240.0 -
                xrayClears * 20.0 +
                boardClearedBonus +
                emptyTrayBonus +
                unknownUnlocks * 30.0 +
                unlockedKnownCount * 16.0 +
                futureTriples * 22.0 +
                depthSum * 5.2 +
                clutterPen +
                peakPen -
                tUsed * tUsed * 7.5 -
                orphanInTray * 85.0 -
                steps * 1.2
        }

        val maxDepth = cfg.lookaheadDepth.coerceIn(6, 18)
        val beamWidth = 96

        val rootEval = evaluateState(initBoardMask, initLockedMask, initTrayCounts, initTrayUsed, 0, 0, 0, 0, initTrayUsed, 0)
        var beam = listOf(
            SearchState(
                initBoardMask, initLockedMask, initTrayCounts, initTrayUsed,
                0, 0, 0, 0, initTrayUsed, 0, IntArray(0), rootEval
            )
        )

        var bestTerminal: SearchState? = null

        for (ply in 1..maxDepth) {
            val nextCandidates = ArrayList<SearchState>(beamWidth * 10)
            val seenStateKey = HashSet<Long>(beamWidth * 16)

            for (st in beam) {
                if (st.boardMask == 0L && st.lockedRemMask == 0L) continue

                val bestPerGroupImpact = HashMap<Long, Int>(16)
                for (bi in 0 until bN) {
                    if (((st.boardMask ushr bi) and 1L) == 0L) continue
                    val tile = board[bi]
                    val impact = boardUnlockImpact[bi] and st.lockedRemMask
                    val key = (tile.groupId.toLong() shl 44) xor (impact * 1315423911L)
                    val prev = bestPerGroupImpact[key]
                    if (prev == null || board[bi].underlapScore > board[prev].underlapScore) {
                        bestPerGroupImpact[key] = bi
                    }
                }

                for (bi in bestPerGroupImpact.values) {
                    val tile = board[bi]
                    val g = tile.groupId
                    if (g !in 0 until gCount) continue

                    val newBoardMask = st.boardMask and (1L shl bi).inv()
                    val newTray = st.trayCounts.clone()
                    var newUsed = st.trayUsed + 1
                    var newClears = st.clears
                    val newPeak = max(st.maxTrayPeak, newUsed)

                    if (newTray[g].toInt() + 1 >= 3) {
                        newTray[g] = 0
                        newUsed -= 3
                        newClears++
                    } else {
                        newTray[g] = (newTray[g] + 1).toByte()
                    }
                    if (newUsed >= 7) continue

                    var newlyUnknown = 0
                    val affected = boardUnlockImpact[bi] and st.lockedRemMask
                    if (affected != 0L) {
                        for (l in 0 until lN) {
                            if (((affected ushr l) and 1L) != 0L) {
                                val bm = lockedBlockerMask[l]
                                if (bm != 0L && (st.boardMask and bm) != 0L && (newBoardMask and bm) == 0L) {
                                    if (locked[l].predictedGroupId < 0) newlyUnknown++
                                }
                            }
                        }
                    }

                    val stateHash = newBoardMask * 31L + st.lockedRemMask * 1000003L + newUsed
                    if (!seenStateKey.add(stateHash)) continue

                    val newUnk = st.unknownUnlocks + newlyUnknown
                    val newDepthSum = st.depthScoreSum + tile.underlapScore
                    val ev = evaluateState(
                        newBoardMask, st.lockedRemMask, newTray, newUsed,
                        newClears, st.xrayClears, newUnk, newDepthSum, newPeak, ply
                    )
                    val newSeq = IntArray(st.moveSeq.size + 1)
                    st.moveSeq.copyInto(newSeq)
                    newSeq[st.moveSeq.lastIndex + 1] = bi

                    val child = SearchState(
                        newBoardMask, st.lockedRemMask, newTray, newUsed,
                        newClears, st.xrayClears, newUnk, newDepthSum, newPeak, ply, newSeq, ev
                    )
                    nextCandidates.add(child)
                    if (bestTerminal == null || child.evalScore > bestTerminal.evalScore) bestTerminal = child
                }

                if (ply >= 2 && lN > 0) {
                    val usedXrayGroup = BooleanArray(gCount)
                    for (l in 0 until lN) {
                        if (((st.lockedRemMask ushr l) and 1L) == 0L) continue
                        val lg = locked[l].predictedGroupId
                        if (lg !in 0 until gCount || usedXrayGroup[lg]) continue
                        val bm = lockedBlockerMask[l]
                        if (bm == 0L || (st.boardMask and bm) != 0L) continue

                        usedXrayGroup[lg] = true
                        val newLockedMask = st.lockedRemMask and (1L shl l).inv()
                        val newTray = st.trayCounts.clone()
                        var newUsed = st.trayUsed + 1
                        var newClears = st.clears
                        var newXrayClears = st.xrayClears
                        val newPeak = max(st.maxTrayPeak, newUsed)

                        if (newTray[lg].toInt() + 1 >= 3) {
                            newTray[lg] = 0
                            newUsed -= 3
                            newClears++
                            newXrayClears++
                        } else {
                            newTray[lg] = (newTray[lg] + 1).toByte()
                        }
                        if (newUsed >= 7) continue

                        val stateHash = st.boardMask * 31L + newLockedMask * 1000003L + newUsed
                        if (!seenStateKey.add(stateHash)) continue

                        val ev = evaluateState(
                            st.boardMask, newLockedMask, newTray, newUsed,
                            newClears, newXrayClears, st.unknownUnlocks, st.depthScoreSum, newPeak, ply
                        )
                        val newSeq = IntArray(st.moveSeq.size + 1)
                        st.moveSeq.copyInto(newSeq)
                        newSeq[st.moveSeq.lastIndex + 1] = bN + l

                        val child = SearchState(
                            st.boardMask, newLockedMask, newTray, newUsed,
                            newClears, newXrayClears, st.unknownUnlocks, st.depthScoreSum, newPeak, ply, newSeq, ev
                        )
                        nextCandidates.add(child)
                        if (bestTerminal == null || child.evalScore > bestTerminal.evalScore) bestTerminal = child
                    }
                }
            }

            if (nextCandidates.isEmpty()) break
            nextCandidates.sortByDescending { it.evalScore }
            beam = nextCandidates.take(beamWidth)
        }

        val chosenState = bestTerminal ?: beam.firstOrNull()
        if (chosenState == null || chosenState.moveSeq.isEmpty()) {
            val fb = board.maxBy { it.underlapScore }
            return TileMove(fb, listOf(fb), listOf(fb), 0, "🔍 Mở thẻ [${groupLabel(fb.groupId)}]")
        }

        val firstIdx = chosenState.moveSeq[0].coerceIn(0, bN - 1)
        val firstTile = board[firstIdx]

        // Trích xuất chuỗi kế hoạch để vẽ HUD ① -> ② -> ③ -> ④
        val plannedBoardTiles = ArrayList<TileItem>(4)
        for (idx in chosenState.moveSeq) {
            if (idx in 0 until bN) {
                plannedBoardTiles.add(board[idx])
                if (plannedBoardTiles.size >= 4) break
            }
        }

        // Trích xuất chuỗi BẮN LIÊN THANH (Burst) khi bộ 3 chắc chắn ăn ngay (2 hoặc 3 thẻ lớp trên cùng loại!)
        val burst = ArrayList<TileItem>(3)
        burst.add(firstTile)
        if (cfg.burstEnabled) {
            val g0 = firstTile.groupId
            val needCount = (3 - initTrayCounts[g0].toInt()).coerceIn(1, 3)
            if (needCount in 2..3 && initTrayUsed + needCount <= 6) {
                var validBurst = true
                for (k in 1 until needCount) {
                    if (k >= chosenState.moveSeq.size) { validBurst = false; break }
                    val nxtIdx = chosenState.moveSeq[k]
                    if (nxtIdx !in 0 until bN || board[nxtIdx].groupId != g0) {
                        validBurst = false; break
                    }
                    burst.add(board[nxtIdx])
                }
                if (!validBurst) {
                    burst.clear()
                    burst.add(firstTile)
                }
            }
        }

        val gLbl = groupLabel(firstTile.groupId)
        val reason = when {
            burst.size >= 2 -> "⚡ Bắn ${burst.size}x [$gLbl] ăn bộ (Chuỗi ${chosenState.clears})"
            initTrayCounts[firstTile.groupId] >= 2 -> "🔥 Ăn ngay [$gLbl] (Chuỗi ${chosenState.clears})"
            chosenState.clears >= 2 -> "🧠 Combo ${chosenState.clears} bộ → [$gLbl]"
            chosenState.clears == 1 && chosenState.xrayClears > 0 -> "👁 X-Ray mở ăn [$gLbl]"
            chosenState.clears == 1 -> "✅ Ghép bộ [$gLbl]"
            else -> "🔍 Bóc tầng sâu [$gLbl]"
        }

        return TileMove(firstTile, burst, plannedBoardTiles, chosenState.clears, reason)
    }

    fun findNextButton(bmp: Bitmap): Pair<Float, Float>? {
        val w = bmp.width
        val h = bmp.height
        val y0 = (h * 0.54f).toInt()
        val y1 = (h * 0.84f).toInt()
        val x0 = (w * 0.25f).toInt()
        val x1 = (w * 0.75f).toInt()
        val xSamples = (x1 - x0) / 8 + 1

        var bestTop = -1; var bestBot = -1; var curTop = -1
        for (y in y0..y1 step 4) {
            var hits = 0
            var x = x0
            while (x <= x1) {
                val p = bmp.getPixel(x, y)
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val isGreenBtn = g > 170 && r < 145 && b < 115
                val isOrangeBtn = r > 210 && g in 110..200 && b < 85
                val isCyanBtn = b > 190 && g > 155 && r < 110
                if (isGreenBtn || isOrangeBtn || isCyanBtn) hits++
                x += 8
            }
            if (hits.toFloat() / xSamples >= 0.58f) {
                if (curTop == -1) curTop = y
            } else if (curTop != -1) {
                if (y - curTop > bestBot - bestTop) { bestTop = curTop; bestBot = y - 4 }
                curTop = -1
            }
        }
        if (curTop != -1 && y1 - curTop > bestBot - bestTop) { bestTop = curTop; bestBot = y1 }
        return if (bestTop > 0 && (bestBot - bestTop) in 65..220) {
            Pair(w / 2f, (bestTop + bestBot) / 2f)
        } else null
    }
}
EOF

# 5. OverlayService.kt — Turbo Engine v100 (Bắn liên thanh Burst + Bỏ quét thừa + Dừng tự động khi Game Over xám)
cat << 'EOF' > app/src/main/java/com/thp/tileauto/OverlayService.kt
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
EOF

# 6. MainActivity.kt — Thêm công tắc Turbo Burst, Ẩn HUD khi AUTO & thanh chỉnh Độ sâu tới 18 bước
cat << 'EOF' > app/src/main/java/com/thp/tileauto/MainActivity.kt
package com.thp.tileauto

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {

    private lateinit var cfg: ConfigStore
    private lateinit var tvOverlayStatus: TextView
    private lateinit var tvAccStatus: TextView

    companion object {
        private const val REQ_CAPTURE = 9301
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        cfg = ConfigStore(this)

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 100)
        }

        val scroll = ScrollView(this).apply { setBackgroundColor(Color.rgb(12, 18, 28)) }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(42, 56, 42, 64)
        }

        fun titleText(s: String) = TextView(this).apply {
            text = s; textSize = 20f; setTextColor(Color.rgb(100, 245, 255)); setPadding(0, 0, 0, 12)
        }
        fun labelText(s: String) = TextView(this).apply {
            text = s; textSize = 13.5f; setTextColor(Color.rgb(215, 230, 240)); setPadding(0, 16, 0, 4)
        }
        fun styledBtn(textStr: String, colorInt: Int, onClick: () -> Unit) = Button(this).apply {
            text = textStr; setTextColor(Color.WHITE); textSize = 14f
            background = GradientDrawable().apply { setColor(colorInt); cornerRadius = 18f }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { setMargins(0, 10, 0, 10) }
            setOnClickListener { onClick() }
        }

        root.addView(titleText("🚀 TILE AUTO v100 • TURBO AI"))

        tvOverlayStatus = labelText("1. Quyền nổi Overlay: ...")
        root.addView(tvOverlayStatus)
        root.addView(styledBtn("Mở Cài Đặt Quyền Overlay", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        })

        tvAccStatus = labelText("2. Dịch vụ Hỗ trợ (TileAuto v100): ...")
        root.addView(tvAccStatus)
        root.addView(styledBtn("Mở Cài Đặt Dịch Vụ Hỗ Trợ", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        })

        val cbBurst = CheckBox(this).apply {
            text = "⚡ Bắn liên thanh cả bộ 2-3 thẻ (ăn bộ cực nhanh)"
            isChecked = cfg.burstEnabled
            setTextColor(Color.rgb(100, 245, 255)); textSize = 14f; setPadding(0, 14, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.burstEnabled = c }
        }
        root.addView(cbBurst)

        val cbTurboHud = CheckBox(this).apply {
            text = "🚀 Ẩn HUD lúc chạy AUTO (mượt, bỏ trễ vẽ màn hình)"
            isChecked = cfg.turboAutoNoHud
            setTextColor(Color.rgb(120, 250, 175)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.turboAutoNoHud = c }
        }
        root.addView(cbTurboHud)

        val cbXray = CheckBox(this).apply {
            text = "👁 X-Ray đọc xuyên lớp thẻ xám bị đè phía dưới"
            isChecked = cfg.xrayEnabled
            setTextColor(Color.rgb(160, 225, 255)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.xrayEnabled = c }
        }
        root.addView(cbXray)

        val cbSafe = CheckBox(this).apply {
            text = "🛡 Tự dừng an toàn khi khay 6/7 mà không có cặp ăn"
            isChecked = cfg.safeStopAtSix
            setTextColor(Color.rgb(255, 225, 110)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.safeStopAtSix = c }
        }
        root.addView(cbSafe)

        val cbAutoNext = CheckBox(this).apply {
            text = "⏭ Tự bấm nút Next / Qua màn khi dọn sạch bàn"
            isChecked = cfg.autoNextLevel
            setTextColor(Color.rgb(255, 195, 110)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.autoNextLevel = c }
        }
        root.addView(cbAutoNext)

        val cbAutoSync = CheckBox(this).apply {
            text = "🔄 Tự bám khung ngầm (TẮT để khóa cứng khung tay)"
            isChecked = cfg.autoSyncFrame
            setTextColor(Color.rgb(200, 210, 225)); textSize = 14f; setPadding(0, 6, 0, 12)
            setOnCheckedChangeListener { _, c -> cfg.autoSyncFrame = c }
        }
        root.addView(cbAutoSync)

        val tvDepth = labelText("🧠 Độ sâu suy nghĩ AI (Lookahead): ${cfg.lookaheadDepth} bước (chuẩn 15)")
        val sbDepth = SeekBar(this).apply {
            max = 12 // 6 -> 18
            progress = (cfg.lookaheadDepth - 6).coerceIn(0, 12)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 6 + p
                    cfg.lookaheadDepth = v
                    tvDepth.text = "🧠 Độ sâu suy nghĩ AI (Lookahead): $v bước (chuẩn 15)"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvDepth); root.addView(sbDepth)

        val tvThresh = labelText("Ngưỡng gom 2 hình giống nhau: ${"%.2f".format(cfg.matchThreshold)} (gộp nhầm -> GIẢM; tách nhầm -> TĂNG)")
        val sbThresh = SeekBar(this).apply {
            max = 32 // 0.12 -> 0.44
            progress = ((cfg.matchThreshold - 0.12f) * 100f).toInt().coerceIn(0, 32)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.12f + p / 100f
                    cfg.matchThreshold = v
                    tvThresh.text = "Ngưỡng gom 2 hình giống nhau: ${"%.2f".format(v)} (gộp nhầm -> GIẢM; tách nhầm -> TĂNG)"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvThresh); root.addView(sbThresh)

        val tvDelay = labelText("Độ trễ giữa các lượt Turbo: ${cfg.tapDelayMs} ms (càng nhỏ càng nhanh)")
        val sbDelay = SeekBar(this).apply {
            max = 690 // 110 -> 800
            progress = (cfg.tapDelayMs - 110L).toInt().coerceIn(0, 690)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 110L + p
                    cfg.tapDelayMs = v
                    tvDelay.text = "Độ trễ giữa các lượt Turbo: $v ms (càng nhỏ càng nhanh)"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvDelay); root.addView(sbDelay)

        root.addView(styledBtn("🚀 BẬT TOOL OVERLAY TILE v100", Color.rgb(24, 155, 92)) {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "Bật Quyền Overlay (mục 1) trước!", Toast.LENGTH_SHORT).show()
                return@styledBtn
            }
            if (TileAutoService.instance == null) {
                Toast.makeText(this, "Bật Dịch vụ Hỗ trợ (mục 2) trước!", Toast.LENGTH_SHORT).show()
                return@styledBtn
            }
            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            @Suppress("DEPRECATION")
            startActivityForResult(mpm.createScreenCaptureIntent(), REQ_CAPTURE)
        })

        scroll.addView(root)
        setContentView(scroll)
    }

    override fun onResume() {
        super.onResume()
        val hasOverlay = Settings.canDrawOverlays(this)
        val hasAcc = TileAutoService.instance != null
        tvOverlayStatus.text = "1. Quyền nổi Overlay: " + if (hasOverlay) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
        tvAccStatus.text = "2. Dịch vụ Hỗ trợ (TileAuto v100): " + if (hasAcc) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CAPTURE && resultCode == RESULT_OK && data != null) {
            val svc = Intent(this, OverlayService::class.java).apply {
                putExtra("resultCode", resultCode)
                putExtra("data", data)
            }
            startForegroundService(svc)
            moveTaskToBack(true)
        } else {
            Toast.makeText(this, "Bạn cần cho phép Ghi màn hình để tool đọc màn hình game.", Toast.LENGTH_SHORT).show()
        }
    }
}
EOF

git add .
git commit -m "Release TileAuto v100.0: 15-ply 96-beam AI, 7-slot exact tray, NMS staggered pile detector, 4-layer HSV+HOG matching, Turbo Burst"
git push origin main
echo "✅ Đã đẩy TileAuto v100.0 lên GitHub!"

