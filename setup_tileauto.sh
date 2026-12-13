#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/tileauto

mkdir -p .github/workflows
mkdir -p app/src/main/java/com/thp/tileauto
mkdir -p app/src/main/res/values
mkdir -p app/src/main/res/xml

# 1. GitHub Actions workflow xuất file TileAuto-v1.0.apk
cat << 'EOF' > .github/workflows/build.yml
name: Build TileAuto v1.0 APK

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
        run: cp app/build/outputs/apk/debug/app-debug.apk app/build/outputs/apk/debug/TileAuto-v1.0.apk

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: TileAuto-v1.0-APK
          path: app/build/outputs/apk/debug/TileAuto-v1.0.apk
EOF

# 2. Cấu hình Gradle
cat << 'EOF' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
EOF

cat << 'EOF' > settings.gradle.kts
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "TileAuto"
include(":app")
EOF

cat << 'EOF' > build.gradle.kts
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
EOF

cat << 'EOF' > app/build.gradle.kts
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.thp.tileauto"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.thp.tileauto"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
}
EOF

# 3. Manifest, Strings & Accessibility Config
cat << 'EOF' > app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

    <application
        android:allowBackup="true"
        android:label="@string/app_name"
        android:theme="@android:style/Theme.DeviceDefault.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".OverlayService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection" />

        <service
            android:name=".TileAutoService"
            android:exported="true"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>
    </application>
</manifest>
EOF

cat << 'EOF' > app/src/main/res/values/strings.xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">TileAuto v1.0</string>
    <string name="acc_desc">Dịch vụ tự động chạm ghép 3 ô cho TileAuto v1.0.</string>
</resources>
EOF

cat << 'EOF' > app/src/main/res/xml/accessibility_service_config.xml
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault"
    android:canPerformGestures="true"
    android:description="@string/acc_desc"
    android:notificationTimeout="100" />
EOF

# 4. ConfigStore.kt — Lưu vùng bàn chơi, vùng khay 7 ô và ngưỡng so khớp hình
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

    // Ngưỡng gom 2 hình vào cùng 1 loại (nhỏ hơn = khắt khe hơn, lớn hơn = thoáng hơn)
    var matchThreshold: Float
        get() = prefs.getFloat("match_threshold", 0.23f).coerceIn(0.12f, 0.42f)
        set(v) { prefs.edit().putFloat("match_threshold", v.coerceIn(0.12f, 0.42f)).apply() }

    var tapDelayMs: Long
        get() = prefs.getLong("tap_delay_ms", 380L).coerceIn(200L, 1200L)
        set(v) { prefs.edit().putLong("tap_delay_ms", v.coerceIn(200L, 1200L)).apply() }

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

# 5. TileAutoService.kt — Dịch vụ Hỗ trợ thực hiện chạm chuẩn xác vào tâm thẻ
cat << 'EOF' > app/src/main/java/com/thp/tileauto/TileAutoService.kt
package com.thp.tileauto

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.view.accessibility.AccessibilityEvent

class TileAutoService : AccessibilityService() {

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

    fun performTap(x: Float, y: Float, durationMs: Long = 55L, onFinished: (() -> Unit)? = null): Boolean {
        val tx = x.coerceAtLeast(4f)
        val ty = y.coerceAtLeast(4f)
        val path = Path().apply { moveTo(tx, ty) }
        val stroke = GestureDescription.StrokeDescription(path, 0L, durationMs.coerceIn(35L, 120L))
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
}
EOF

# 6. TileSolver.kt — Tự bắt thanh khay 7 ô + tách thẻ sáng lớp trên + gom nhóm hình không cần mẫu trước + AI tối ưu ghép 3
cat << 'EOF' > app/src/main/java/com/thp/tileauto/TileSolver.kt
package com.thp.tileauto

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.RectF
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

data class IconSignature(
    val rGrid: FloatArray,
    val gGrid: FloatArray,
    val bGrid: FloatArray,
    val fgMask: BooleanArray,
    val fgCount: Int,
    val colorHist: FloatArray // 12 Hue bins + 3 Lum bins = 15 bins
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

data class TileScan(
    val boardTiles: List<TileItem>,
    val trayTiles: List<TileItem>,
    val groupCount: Int
)

data class TileMove(
    val tile: TileItem?,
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

    // Tự động tìm thanh khay tối 7 ô ở gần đáy màn hình và vùng bàn chơi phía trên (tránh đồng hồ/vòng quay)
    fun autoDetectFrames(bmp: Bitmap): AutoFrameResult? {
        val w = bmp.width
        val h = bmp.height
        if (w < 300 || h < 500) return null

        // Lấy màu nền chủ đạo (xanh lá pastel của Widgetable) từ 2 mép trái/phải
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
                // Chấp nhận cả phần thanh khay tối lẫn các thẻ trắng đã nằm trong khay
                val isDarkBar = lum < 138.0 && ch < 48 && diffBg > 45.0
                val isWhiteTile = lum > 222.0 && ch < 32 && diffBg > 32.0
                if (isDarkBar || isWhiteTile) hits++
                x += 4
            }
            rowIsTray[ry] = hits.toFloat() / xSamples >= 0.72f
        }

        // Tìm dải ngang tương ứng với thanh khay 7 ô (chiều cao ~50..210px)
        var bestTop = -1; var bestBot = -1
        var curTop = -1
        for (ry in 0 until scanH) {
            if (rowIsTray[ry]) {
                if (curTop == -1) curTop = ry
            } else if (curTop != -1) {
                val span = ry - curTop
                if (span in (w * 0.06f).toInt()..(w * 0.22f).toInt()) {
                    if (bestTop == -1 || span > (bestBot - bestTop)) {
                        bestTop = curTop; bestBot = ry - 1
                    }
                }
                curTop = -1
            }
        }
        if (curTop != -1) {
            val span = scanH - curTop
            if (span in (w * 0.06f).toInt()..(w * 0.22f).toInt()) {
                if (bestTop == -1 || span > (bestBot - bestTop)) {
                    bestTop = curTop; bestBot = scanH - 1
                }
            }
        }
        if (bestTop < 0) return null

        // Quét ngang trong dải thanh khay để khóa chính xác 2 mép trái/phải
        val colHits = IntArray(w)
        val midY1 = bestTop + (bestBot - bestTop) / 3
        val midY2 = bestTop + (bestBot - bestTop) * 2 / 3
        for (ry in intArrayOf(midY1, midY2)) {
            val rowOff = ry * w
            for (x in (w * 0.02f).toInt()..(w * 0.98f).toInt()) {
                val p = buf[rowOff + x]
                val diffBg = rgbDist(Color.red(p), Color.green(p), Color.blue(p), bgR, bgG, bgB)
                if (diffBg > 38.0) colHits[x]++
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

        val trayTop = (yStart + bestTop - 10f).coerceAtLeast(h * 0.65f)
        val trayBot = (yStart + bestBot + 10f).coerceAtMost(h - 30f)
        val trayRect = RectF(
            (leftX - 8f).coerceAtLeast(10f),
            trayTop,
            (rightX + 8f).coerceAtMost(w - 10f),
            trayBot
        )

        val boardRect = RectF(
            w * 0.03f,
            h * 0.275f,
            w * 0.97f,
            (trayTop - 18f).coerceAtLeast(h * 0.45f)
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

    fun isFrameStable(bmp1: Bitmap, bmp2: Bitmap, boardRect: RectF, trayRect: RectF): Boolean {
        return countChangedSamples(bmp1, bmp2, boardRect, trayRect) <= 1
    }

    private fun extractSignature(
        buf: IntArray,
        bw: Int,
        bh: Int,
        bLeft: Int,
        bTop: Int,
        tileRect: RectF
    ): IconSignature {
        val rGrid = FloatArray(G2)
        val gGrid = FloatArray(G2)
        val bGrid = FloatArray(G2)
        val fgMask = BooleanArray(G2)
        val hist = FloatArray(15)
        var fgCount = 0

        val w = tileRect.width()
        val h = tileRect.height()
        // Quét vùng lõi 76% bên trong mặt trắng của thẻ (tránh viền ngoài & bo góc)
        val x0 = tileRect.left + w * 0.12f
        val y0 = tileRect.top + h * 0.12f
        val iw = w * 0.76f
        val ih = h * 0.76f
        val hsv = FloatArray(3)

        for (gy in 0 until G) {
            val pyBase = (y0 + ((gy + 0.5f) / G) * ih).toInt()
            val rowOff = gy * G
            for (gx in 0 until G) {
                val pxBase = (x0 + ((gx + 0.5f) / G) * iw).toInt()

                // Trung bình nhẹ cụm 3x3 pixel để chống răng cưa đường viền nét vẽ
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
                val r = sr / 9
                val g = sg / 9
                val b = sb / 9
                val idx = rowOff + gx
                rGrid[idx] = r / 255f
                gGrid[idx] = g / 255f
                bGrid[idx] = b / 255f

                val lum = 0.299 * r + 0.587 * g + 0.114 * b
                val ch = max(r, max(g, b)) - min(r, min(g, b))
                if (lum < 224.0 || ch > 26) {
                    fgMask[idx] = true
                    fgCount++
                    Color.RGBToHSV(r, g, b, hsv)
                    if (hsv[1] >= 0.18f && hsv[2] >= 0.22f) {
                        val hBin = ((hsv[0] / 30f).toInt()).coerceIn(0, 11)
                        hist[hBin] += 1f
                    } else {
                        val lBin = when {
                            lum < 95.0 -> 12
                            lum < 175.0 -> 13
                            else -> 14
                        }
                        hist[lBin] += 1f
                    }
                }
            }
        }

        if (fgCount > 0) {
            val inv = 1f / fgCount
            for (i in hist.indices) hist[i] *= inv
        }
        return IconSignature(rGrid, gGrid, bGrid, fgMask, fgCount, hist)
    }

    // So khớp 2 hình: sai số RGB trên vùng hình lõi (có trượt bù ±1 ô) + sai số phân bố màu sắc
    private fun iconDistance(a: IconSignature, b: IconSignature): Float {
        if (a.fgCount < 6 || b.fgCount < 6) return 1.0f

        var histDiff = 0f
        for (i in a.colorHist.indices) histDiff += abs(a.colorHist[i] - b.colorHist[i])
        histDiff *= 0.5f // 0..1
        // Loại nhanh các cặp màu hoàn toàn khác biệt (vd: chuối vàng vs dâu đỏ)
        if (histDiff > 0.72f) return 0.75f + histDiff * 0.25f

        var bestSpatial = 999f
        for (dy in -1..1) {
            for (dx in -1..1) {
                var diffSum = 0f
                var unionCnt = 0
                for (y in 1 until G - 1) {
                    val rowA = y * G
                    val rowB = (y + dy) * G
                    for (x in 1 until G - 1) {
                        val ia = rowA + x
                        val ib = rowB + (x + dx)
                        if (a.fgMask[ia] || b.fgMask[ib]) {
                            val dr = a.rGrid[ia] - b.rGrid[ib]
                            val dg = a.gGrid[ia] - b.gGrid[ib]
                            val db = a.bGrid[ia] - b.bGrid[ib]
                            diffSum += sqrt(dr * dr + dg * dg + db * db)
                            unionCnt++
                        }
                    }
                }
                if (unionCnt >= 8) {
                    val norm = (diffSum / unionCnt) / 1.732f
                    if (norm < bestSpatial) bestSpatial = norm
                }
            }
        }
        if (bestSpatial > 90f) return 1.0f
        return bestSpatial * 0.72f + histDiff * 0.28f
    }

    // Tìm toàn bộ mặt thẻ trắng sáng đang bấm được trong vùng rect (chạy cho cả bàn chơi lẫn thanh khay 7 ô)
    private fun detectWhiteTilesInRegion(
        bmp: Bitmap,
        region: RectF,
        isTray: Boolean,
        screenW: Int,
        bgR: Int,
        bgG: Int,
        bgB: Int,
        startId: Int
    ): List<TileItem> {
        val rL = region.left.toInt().coerceIn(0, bmp.width - 20)
        val rT = region.top.toInt().coerceIn(0, bmp.height - 20)
        val rR = region.right.toInt().coerceIn(rL + 19, bmp.width - 1)
        val rB = region.bottom.toInt().coerceIn(rT + 19, bmp.height - 1)
        val bw = rR - rL + 1
        val bh = rB - rT + 1

        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, rL, rT, bw, bh)

        val step = 2
        val mw = (bw - 1) / step + 1
        val mh = (bh - 1) / step + 1
        if (mw < 8 || mh < 8) return emptyList()

        val whiteMask = BooleanArray(mw * mh)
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
                // Mặt thẻ lớp trên luôn trắng sáng (>220) và ít màu (ch<=38), tách biệt hoàn toàn với thẻ xám bị đè (<175) và nền xanh
                if (lum >= 220.0 && ch <= 38 && (isTray || diffBg >= 28.0)) {
                    whiteMask[mOff + gx] = true
                }
            }
        }

        // BFS 4-hướng (KHÔNG nhảy qua viền đen 4-6px giữa 2 thẻ xếp sát nhau!)
        val visited = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        val rawBoxes = ArrayList<RectF>(48)

        val minSidePx = (screenW * 0.062f).toInt().coerceAtLeast(48)
        val minPixels = ((minSidePx / step) * 4).coerceAtLeast(35)

        for (i in whiteMask.indices) {
            if (!whiteMask[i] || visited[i]) continue
            var qh = 0; var qt = 0
            var minX = Int.MAX_VALUE; var maxX = -1
            var minY = Int.MAX_VALUE; var maxY = -1
            visited[i] = true
            queue[qt++] = i

            while (qh < qt) {
                val cur = queue[qh++]
                val gx = cur % mw
                val gy = cur / mw
                if (gx < minX) minX = gx
                if (gx > maxX) maxX = gx
                if (gy < minY) minY = gy
                if (gy > maxY) maxY = gy

                if (gx > 0 && whiteMask[cur - 1] && !visited[cur - 1]) { visited[cur - 1] = true; queue[qt++] = cur - 1 }
                if (gx + 1 < mw && whiteMask[cur + 1] && !visited[cur + 1]) { visited[cur + 1] = true; queue[qt++] = cur + 1 }
                if (gy > 0 && whiteMask[cur - mw] && !visited[cur - mw]) { visited[cur - mw] = true; queue[qt++] = cur - mw }
                if (gy + 1 < mh && whiteMask[cur + mw] && !visited[cur + mw]) { visited[cur + mw] = true; queue[qt++] = cur + mw }
            }

            if (qt >= minPixels) {
                val boxW = (maxX - minX + 1) * step
                val boxH = (maxY - minY + 1) * step
                if (boxW >= minSidePx && boxH >= minSidePx) {
                    rawBoxes.add(
                        RectF(
                            (rL + minX * step).toFloat(),
                            (rT + minY * step).toFloat(),
                            (rL + maxX * step + step).toFloat(),
                            (rT + maxY * step + step).toFloat()
                        )
                    )
                }
            }
        }

        if (rawBoxes.isEmpty()) return emptyList()

        // Ước lượng kích thước chuẩn của 1 thẻ để tự tách nếu 2 thẻ sát cạnh nhau vô tình dính cụm
        val smallSides = rawBoxes.map { min(it.width(), it.height()) }.sorted()
        val estTile = smallSides[smallSides.size / 2].coerceIn(screenW * 0.075f, screenW * 0.175f)
        val splitBoxes = ArrayList<RectF>(rawBoxes.size + 8)

        for (box in rawBoxes) {
            val nx = if (box.width() >= estTile * 1.68f) (box.width() / estTile).roundToInt().coerceIn(1, 7) else 1
            val ny = if (!isTray && box.height() >= estTile * 1.68f) (box.height() / estTile).roundToInt().coerceIn(1, 7) else 1

            if (nx == 1 && ny == 1) {
                val aspect = box.width() / box.height()
                if (aspect in 0.65f..1.50f && box.width() <= screenW * 0.24f && box.height() <= screenW * 0.24f) {
                    splitBoxes.add(box)
                }
            } else {
                val subW = box.width() / nx
                val subH = box.height() / ny
                for (ry in 0 until ny) {
                    for (rx in 0 until nx) {
                        val sb = RectF(
                            box.left + rx * subW,
                            box.top + ry * subH,
                            box.left + (rx + 1) * subW,
                            box.top + (ry + 1) * subH
                        )
                        // Xác nhận ô con thật sự có viền trắng của thẻ
                        val gL = ((sb.left - rL) / step).toInt().coerceIn(0, mw - 1)
                        val gR = ((sb.right - rL) / step).toInt().coerceIn(gL, mw - 1)
                        val gT = ((sb.top - rT) / step).toInt().coerceIn(0, mh - 1)
                        val gB = ((sb.bottom - rT) / step).toInt().coerceIn(gT, mh - 1)
                        var wHits = 0; var tot = 0
                        for (gy in gT..gB) {
                            val rOff = gy * mw
                            for (gx in gL..gR) {
                                if (whiteMask[rOff + gx]) wHits++
                                tot++
                            }
                        }
                        if (tot > 0 && wHits.toFloat() / tot >= 0.14f) {
                            splitBoxes.add(sb)
                        }
                    }
                }
            }
        }

        // Loại bỏ box lồng nhau (ví dụ chấm trắng bên trong một icon lớn bị tách thành box con)
        val cleanBoxes = ArrayList<RectF>(splitBoxes.size)
        for (i in splitBoxes.indices) {
            val a = splitBoxes[i]
            var nested = false
            for (j in splitBoxes.indices) {
                if (i == j) continue
                val b = splitBoxes[j]
                if (b.width() * b.height() > a.width() * a.height() * 1.15f &&
                    b.contains(a.centerX(), a.centerY())
                ) {
                    nested = true; break
                }
            }
            if (!nested) cleanBoxes.add(a)
        }

        if (isTray) {
            cleanBoxes.sortBy { it.left }
        } else {
            cleanBoxes.sortWith(compareBy<RectF> { (it.top / 40f).toInt() }.thenBy { it.left })
        }

        val items = ArrayList<TileItem>(cleanBoxes.size)
        var curId = startId

        for (box in cleanBoxes) {
            val sig = extractSignature(buf, bw, bh, rL, rT, box)
            // Đếm điểm thẻ xám bị đè ngay xung quanh/phía trên thẻ này để ưu tiên mở chồng thẻ sâu
            var underScore = 0
            if (!isTray) {
                val probePts = arrayOf(
                    Pair(box.centerX(), box.top - 18f),
                    Pair(box.left + box.width() * 0.25f, box.top - 22f),
                    Pair(box.right - box.width() * 0.25f, box.top - 22f),
                    Pair(box.centerX(), box.top - 34f),
                    Pair(box.left - 16f, box.centerY()),
                    Pair(box.right + 16f, box.centerY()),
                    Pair(box.centerX(), box.bottom + 26f)
                )
                for ((pxF, pyF) in probePts) {
                    val lx = (pxF.toInt() - rL)
                    val ly = (pyF.toInt() - rT)
                    if (lx in 0 until bw && ly in 0 until bh) {
                        val p = buf[ly * bw + lx]
                        val lum = pixelLum(p)
                        val ch = pixelChroma(p)
                        val diffBg = rgbDist(Color.red(p), Color.green(p), Color.blue(p), bgR, bgG, bgB)
                        if (lum in 70.0..178.0 && ch < 42 && diffBg > 32.0) underScore++
                    }
                }
            }

            items.add(
                TileItem(
                    id = curId++,
                    isTray = isTray,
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

    fun scanScreen(bmp: Bitmap, cfg: ConfigStore): TileScan {
        val w = bmp.width
        val h = bmp.height
        val boardRect = cfg.boardRect
        val trayRect = cfg.trayRect

        // Lấy mẫu màu nền từ 2 mép trái/phải của vùng bàn chơi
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

        val boardTiles = detectWhiteTilesInRegion(bmp, boardRect, false, w, bgR, bgG, bgB, 0)
        val trayTiles = detectWhiteTilesInRegion(bmp, trayRect, true, w, bgR, bgG, bgB, boardTiles.size)

        val all = ArrayList<TileItem>(boardTiles.size + trayTiles.size)
        all.addAll(boardTiles)
        all.addAll(trayTiles)

        if (all.isEmpty()) return TileScan(emptyList(), emptyList(), 0)

        // Tính ma trận khoảng cách giữa tất cả các thẻ
        val n = all.size
        val dist = Array(n) { FloatArray(n) }
        for (i in 0 until n) {
            for (j in i + 1 until n) {
                val d = iconDistance(all[i].sig, all[j].sig)
                dist[i][j] = d
                dist[j][i] = d
            }
        }

        // Gom cụm liên kết hoàn chỉnh (Complete-Linkage): mọi thẻ trong 1 nhóm đều phải giống nhau thật sự
        val clusters = ArrayList<MutableList<Int>>(n)
        for (i in 0 until n) clusters.add(mutableListOf(i))

        val thresh = cfg.matchThreshold
        while (clusters.size > 1) {
            var bestA = -1; var bestB = -1
            var bestMaxD = Float.MAX_VALUE
            for (i in clusters.indices) {
                for (j in i + 1 until clusters.size) {
                    var maxPairD = 0f
                    for (u in clusters[i]) {
                        for (v in clusters[j]) {
                            if (dist[u][v] > maxPairD) maxPairD = dist[u][v]
                        }
                    }
                    if (maxPairD < bestMaxD) {
                        bestMaxD = maxPairD
                        bestA = i; bestB = j
                    }
                }
            }
            if (bestA >= 0 && bestMaxD <= thresh) {
                clusters[bestA].addAll(clusters[bestB])
                clusters.removeAt(bestB)
            } else {
                break
            }
        }

        // Sắp xếp nhóm theo số lượng giảm dần để nhãn A, B, C dễ nhìn nhất
        clusters.sortByDescending { it.size }
        for ((gIdx, cl) in clusters.withIndex()) {
            for (itemIdx in cl) all[itemIdx].groupId = gIdx
        }

        return TileScan(boardTiles, trayTiles, clusters.size)
    }

    fun groupLabel(groupId: Int): String {
        if (groupId < 0) return "?"
        val alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return if (groupId < 26) alphabet[groupId].toString()
        else "${alphabet[groupId % 26]}${groupId / 26}"
    }

    // AI chọn thẻ tối ưu: ưu tiên ăn ngay bộ 3 -> hoàn thiện cặp khay -> ăn bộ 3 trên bàn -> lật chồng thẻ sâu
    fun findBestTap(
        scan: TileScan,
        cfg: ConfigStore,
        failedTapKeys: Set<Pair<Int, Int>> = emptySet()
    ): TileMove {
        val board = scan.boardTiles.filter { t ->
            !failedTapKeys.contains(Pair((t.cx / 28f).toInt(), (t.cy / 28f).toInt()))
        }
        if (board.isEmpty()) return TileMove(null, "Không có thẻ bấm được")

        val trayCount = HashMap<Int, Int>()
        for (t in scan.trayTiles) trayCount[t.groupId] = (trayCount[t.groupId] ?: 0) + 1

        val boardByGroup = HashMap<Int, MutableList<TileItem>>()
        for (t in board) boardByGroup.getOrPut(t.groupId) { mutableListOf() }.add(t)

        val freeSlots = (7 - scan.trayTiles.size).coerceAtLeast(0)

        fun pickBestInGroup(gId: Int): TileItem {
            val list = boardByGroup[gId]!!
            // Ưu tiên thẻ đang đè nhiều thẻ xám phía dưới nhất (mở rộng tầm nhìn bàn chơi)
            return list.maxWith(compareBy<TileItem> { it.underlapScore }.thenByDescending { it.cy })
        }

        // 1. ĂN NGAY BỘ 3 (Khay đang có 2 thẻ + Bàn có ít nhất 1 thẻ cùng nhóm)
        val instantGroups = boardByGroup.keys.filter { (trayCount[it] ?: 0) >= 2 }
        if (instantGroups.isNotEmpty()) {
            val bestG = instantGroups.maxBy { g ->
                pickBestInGroup(g).underlapScore * 10 + (boardByGroup[g]?.size ?: 0)
            }
            val tile = pickBestInGroup(bestG)
            return TileMove(tile, "🔥 Ăn ngay bộ 3 [${groupLabel(bestG)}]!")
        }

        // Bảo vệ khay 6/7: chỉ còn 1 ô trống mà không có cặp nào ăn ngay được -> DỪNG AN TOÀN tránh thua!
        if (freeSlots <= 1 && cfg.safeStopAtSix) {
            return TileMove(null, "⚠ Khay 6/7 không có cặp ăn — DỪNG AN TOÀN (bấm Trộn/Đẩy)!", dangerStop = true)
        }

        // 2. HOÀN THIỆN BỘ 3 TỪ KHAY ĐANG CÓ 1 (Khay = 1, Bàn >= 2, còn >= 2 ô trống)
        if (freeSlots >= 2) {
            val finishOneGroups = boardByGroup.keys.filter {
                (trayCount[it] ?: 0) == 1 && (boardByGroup[it]?.size ?: 0) >= 2
            }
            if (finishOneGroups.isNotEmpty()) {
                val bestG = finishOneGroups.maxBy { g ->
                    pickBestInGroup(g).underlapScore * 12 + (boardByGroup[g]?.size ?: 0) * 3
                }
                val tile = pickBestInGroup(bestG)
                return TileMove(tile, "⚡ Ghép tiếp [${groupLabel(bestG)}] (2/3)")
            }
        }

        // 3. ĂN TRỌN BỘ 3 ĐANG LỘ TRÊN BÀN (Bàn >= 3, còn >= 3 ô trống)
        if (freeSlots >= 3) {
            val boardTripleGroups = boardByGroup.keys.filter { (boardByGroup[it]?.size ?: 0) >= 3 }
            if (boardTripleGroups.isNotEmpty()) {
                val bestG = boardTripleGroups.maxBy { g ->
                    val maxUnder = boardByGroup[g]!!.maxOf { it.underlapScore }
                    val cnt = boardByGroup[g]!!.size
                    maxUnder * 15 + cnt * 4
                }
                val tile = pickBestInGroup(bestG)
                return TileMove(tile, "✅ Bắt đầu ăn bộ 3 [${groupLabel(bestG)}]")
            }
        }

        // 4. CHƯA ĐỦ BỘ 3 LỘ SẴN -> Ưu tiên lật thẻ đè lên chồng sâu + có sẵn đồng đội trong khay/trên bàn
        var bestTile = board[0]
        var bestScore = Double.NEGATIVE_INFINITY
        for (t in board) {
            val tc = trayCount[t.groupId] ?: 0
            val bc = boardByGroup[t.groupId]?.size ?: 1
            var sc = t.underlapScore * 18.0
            if (tc == 1) sc += 26.0 // nối sẵn thành đôi 2/3 trong khay để chờ thẻ thứ 3 ló ra
            else if (bc >= 2 && freeSlots >= 3) sc += 16.0
            if (tc == 0 && bc == 1 && freeSlots <= 2) sc -= 40.0
            if (sc > bestScore) {
                bestScore = sc
                bestTile = t
            }
        }
        return TileMove(bestTile, "🔍 Lật mở thẻ [${groupLabel(bestTile.groupId)}]")
    }

    // Dò nút lớn căn giữa (Next / Continue / Replay) khi hết màn nếu người dùng bật Auto qua màn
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

# 7. CalibrationView.kt — Kéo chỉnh 2 chấm góc cho Vùng Bàn Chơi & Vùng Khay 7 Ô
cat << 'EOF' > app/src/main/java/com/thp/tileauto/CalibrationView.kt
package com.thp.tileauto

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.hypot

class CalibrationView(
    context: Context,
    initialBoard: RectF,
    initialTray: RectF
) : View(context) {

    val boardRect = RectF(initialBoard)
    val trayRect = RectF(initialTray)

    private val bgPaint = Paint().apply { color = Color.argb(115, 0, 0, 0) }
    private val boardStroke = Paint().apply {
        color = Color.rgb(0, 235, 130)
        style = Paint.Style.STROKE
        strokeWidth = 6f
    }
    private val trayStroke = Paint().apply {
        color = Color.rgb(255, 205, 40)
        style = Paint.Style.STROKE
        strokeWidth = 6f
    }
    private val slotPaint = Paint().apply {
        color = Color.argb(150, 255, 205, 40)
        style = Paint.Style.STROKE
        strokeWidth = 2.5f
    }
    private val handlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.FILL
    }
    private val handleRingPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(20, 25, 35)
        style = Paint.Style.STROKE
        strokeWidth = 4f
    }
    private val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 30f
        isFakeBoldText = true
    }

    private var activeTarget = 0
    private var lastX = 0f
    private var lastY = 0f

    fun setRects(b: RectF, t: RectF) {
        boardRect.set(b)
        trayRect.set(t)
        invalidate()
    }

    private fun drawHandle(canvas: Canvas, x: Float, y: Float) {
        canvas.drawCircle(x, y, 26f, handlePaint)
        canvas.drawCircle(x, y, 26f, handleRingPaint)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)

        canvas.drawRect(boardRect, boardStroke)
        drawHandle(canvas, boardRect.left, boardRect.top)
        drawHandle(canvas, boardRect.right, boardRect.bottom)
        canvas.drawText("VÙNG THẺ BÀN CHƠI (dưới Vòng quay, trên Khay)", boardRect.left, (boardRect.top - 16f).coerceAtLeast(48f), labelPaint)

        canvas.drawRect(trayRect, trayStroke)
        val sw = trayRect.width() / 7f
        for (i in 1..6) {
            canvas.drawLine(trayRect.left + i * sw, trayRect.top, trayRect.left + i * sw, trayRect.bottom, slotPaint)
        }
        drawHandle(canvas, trayRect.left, trayRect.top)
        drawHandle(canvas, trayRect.right, trayRect.bottom)
        canvas.drawText("KHAY 7 Ô (ôm thanh ngang tối)", trayRect.left, (trayRect.top - 14f).coerceAtLeast(48f), labelPaint)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x
        val y = event.y
        when (event.action) {
            MotionEvent.ACTION_DOWN -> {
                activeTarget = when {
                    hypot(x - boardRect.right, y - boardRect.bottom) <= 75f -> 2
                    hypot(x - boardRect.left, y - boardRect.top) <= 75f -> 3
                    hypot(x - trayRect.right, y - trayRect.bottom) <= 75f -> 5
                    hypot(x - trayRect.left, y - trayRect.top) <= 75f -> 6
                    boardRect.contains(x, y) -> 1
                    trayRect.contains(x, y) -> 4
                    else -> 0
                }
                lastX = x; lastY = y
                return activeTarget != 0
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = x - lastX
                val dy = y - lastY
                when (activeTarget) {
                    1 -> boardRect.offset(dx, dy)
                    2 -> {
                        boardRect.right = (boardRect.right + dx).coerceAtLeast(boardRect.left + 260f)
                        boardRect.bottom = (boardRect.bottom + dy).coerceAtLeast(boardRect.top + 260f)
                    }
                    3 -> {
                        boardRect.left = (boardRect.left + dx).coerceAtMost(boardRect.right - 260f)
                        boardRect.top = (boardRect.top + dy).coerceAtMost(boardRect.bottom - 260f)
                    }
                    4 -> trayRect.offset(dx, dy)
                    5 -> {
                        trayRect.right = (trayRect.right + dx).coerceAtLeast(trayRect.left + 260f)
                        trayRect.bottom = (trayRect.bottom + dy).coerceAtLeast(trayRect.top + 70f)
                    }
                    6 -> {
                        trayRect.left = (trayRect.left + dx).coerceAtMost(trayRect.right - 260f)
                        trayRect.top = (trayRect.top + dy).coerceAtMost(trayRect.bottom - 70f)
                    }
                }
                lastX = x; lastY = y
                invalidate()
                return activeTarget != 0
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> activeTarget = 0
        }
        return super.onTouchEvent(event)
    }
}
EOF

# 8. TileHudView.kt — Lớp phủ AI HUD vẽ rõ nhóm hình A/B/C... trên từng thẻ + đánh dấu ô sắp bấm
cat << 'EOF' > app/src/main/java/com/thp/tileauto/TileHudView.kt
package com.thp.tileauto

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.View

class TileHudView(context: Context) : View(context) {

    private var boardRect = RectF()
    private var trayRect = RectF()
    private var scan: TileScan? = null
    private var move: TileMove? = null
    private var banner: String = ""

    private val palette = intArrayOf(
        Color.rgb(80, 235, 160),
        Color.rgb(90, 200, 255),
        Color.rgb(255, 205, 65),
        Color.rgb(255, 115, 130),
        Color.rgb(200, 130, 255),
        Color.rgb(255, 150, 75),
        Color.rgb(75, 245, 245),
        Color.rgb(255, 120, 210),
        Color.rgb(175, 245, 80),
        Color.rgb(135, 165, 255)
    )

    private val regionPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(75, 120, 220, 255)
        style = Paint.Style.STROKE
        strokeWidth = 2.5f
    }
    private val boxStrokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 4.5f
    }
    private val targetFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(95, 50, 255, 145)
        style = Paint.Style.FILL
    }
    private val targetBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(60, 255, 145)
        style = Paint.Style.STROKE
        strokeWidth = 7f
    }
    private val pillBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(225, 16, 22, 34)
        style = Paint.Style.FILL
    }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 24f
        isFakeBoldText = true
        textAlign = Paint.Align.CENTER
    }

    fun updateAnalysis(boardRect: RectF, trayRect: RectF, scan: TileScan?, move: TileMove?, banner: String = "") {
        this.boardRect = RectF(boardRect)
        this.trayRect = RectF(trayRect)
        this.scan = scan
        this.move = move
        this.banner = banner
        postInvalidate()
    }

    fun clearAnalysis() {
        this.scan = null
        this.move = null
        this.banner = ""
        postInvalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val sc = scan ?: return

        canvas.drawRect(boardRect, regionPaint)
        canvas.drawRect(trayRect, regionPaint)

        val chosenId = move?.tile?.id ?: -1

        fun drawTileList(list: List<TileItem>) {
            for (t in list) {
                val col = palette[t.groupId.coerceAtLeast(0) % palette.size]
                val isChosen = !t.isTray && t.id == chosenId

                if (isChosen) {
                    canvas.drawRoundRect(t.rect, 14f, 14f, targetFillPaint)
                    canvas.drawRoundRect(t.rect, 14f, 14f, targetBorderPaint)
                } else {
                    boxStrokePaint.color = col
                    canvas.drawRoundRect(t.rect, 12f, 12f, boxStrokePaint)
                }

                val lbl = TileSolver.groupLabel(t.groupId)
                val bx = t.rect.left + 22f
                val by = t.rect.top + 24f
                canvas.drawRoundRect(RectF(bx - 18f, by - 20f, bx + 18f, by + 8f), 8f, 8f, pillBgPaint)
                textPaint.color = col
                textPaint.textSize = 22f
                canvas.drawText(lbl, bx, by + 1f, textPaint)
            }
        }

        drawTileList(sc.boardTiles)
        drawTileList(sc.trayTiles)

        move?.tile?.let { target ->
            val tag = "★ BẤM [${TileSolver.groupLabel(target.groupId)}]"
            textPaint.textSize = 23f
            val tw = textPaint.measureText(tag)
            val py = (target.rect.bottom + 30f).coerceAtMost(trayRect.top - 10f)
            canvas.drawRoundRect(
                RectF(target.cx - tw / 2f - 14f, py - 22f, target.cx + tw / 2f + 14f, py + 10f),
                10f, 10f, pillBgPaint
            )
            textPaint.color = Color.rgb(110, 255, 175)
            canvas.drawText(tag, target.cx, py + 1f, textPaint)
        }

        val reason = move?.reason ?: "Bàn:${sc.boardTiles.size} | Khay:${sc.trayTiles.size}/7"
        val legend = "${if (banner.isNotEmpty()) "$banner | " else ""}Khay:${sc.trayTiles.size}/7 • $reason"
        textPaint.textSize = 22f
        val lw = textPaint.measureText(legend)
        val ly = (trayRect.top - 18f).coerceAtLeast(boardRect.top + 36f)
        canvas.drawRoundRect(
            RectF(width / 2f - lw / 2f - 16f, ly - 24f, width / 2f + lw / 2f + 16f, ly + 10f),
            12f, 12f, pillBgPaint
        )
        textPaint.color = if (move?.dangerStop == true) Color.rgb(255, 120, 120) else Color.rgb(230, 248, 255)
        canvas.drawText(legend, width / 2f, ly + 1f, textPaint)
    }
}
EOF

# 9. OverlayService.kt — Thanh nổi điều khiển, Auto Soi không chớp & Auto chạm nhanh chính xác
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

    private val failedTaps = mutableSetOf<Pair<Int, Int>>()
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
            NotificationChannel(chId, "TileAuto v1.0 Service", NotificationManager.IMPORTANCE_LOW)
        )
        val notif = Notification.Builder(this, chId)
            .setContentTitle("TileAuto v1.0 • Match-3 AI")
            .setContentText("Đang chạy thanh điều khiển nổi & nhận diện thẻ")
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
            if (!urgentCapture && now - lastFrameTick < 25L) {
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
        mainHandler.post {
            headerText?.text = "🍓 TILE AUTO v1.0 $lockIcon Ngưỡng:$thStr"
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
            failedTaps.clear()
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

    private fun captureCleanSnapshot(forceHideBar: Boolean = false): Bitmap? {
        val hideBar = forceHideBar || barOverlapsGame()
        urgentCapture = true
        try {
            val seqBefore = frameSeq
            val latch = CountDownLatch(1)
            mainHandler.post {
                hudView?.visibility = View.GONE
                if (hideBar) barView?.visibility = View.GONE
                latch.countDown()
            }
            latch.await(120L, TimeUnit.MILLISECONDS)

            var waited = 0
            while (frameSeq == seqBefore && waited < 200) {
                Thread.sleep(20L)
                waited += 20
            }
            Thread.sleep(25L)
            return getSnapshotCopy()
        } finally {
            urgentCapture = false
        }
    }

    private fun captureStableCleanSnapshot(): Bitmap? {
        var prev = captureCleanSnapshot(forceHideBar = false) ?: return null
        for (i in 0 until 2) {
            Thread.sleep(115L)
            val curr = getSnapshotCopy() ?: return prev
            if (TileSolver.isFrameStable(prev, curr, cfg.boardRect, cfg.trayRect)) {
                prev.recycle()
                return curr
            }
            prev.recycle()
            prev = curr
        }
        return prev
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
                setColor(Color.argb(242, 16, 24, 34))
                cornerRadius = 22f
                setStroke(3, Color.rgb(110, 245, 165))
            }
        }

        val header = TextView(this).apply {
            text = "🍓 TILE AUTO v1.0 🔒 Ngưỡng:${"%.2f".format(cfg.matchThreshold)}"
            setTextColor(Color.rgb(120, 250, 175))
            textSize = 10.5f
        }
        headerText = header

        statusText = TextView(this).apply {
            text = "Bấm 🎯 TỰ CĂN khi vào màn rồi bấm SOI / AUTO!"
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
                setPadding(10, 5, 10, 5)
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
                failedTaps.clear()
                emptyBoardTicks = 0
                updateKeepScreenOn()
                updateStatus("🍓 TileAuto đang tự ghép 3 ô...")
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
                updateStatus("👁 A-SOI: đang gom nhóm các thẻ...")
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
                executeSingleTap(isAuto = false)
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
        row2.addView(btnAutoCalib); row2.addView(btnCalib); row2.addView(btnHud); row2.addView(btnClose)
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
                failedTaps.clear()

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
                failedTaps.clear()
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
                Thread.sleep(160L)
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
                while (autoSoiRunning && !autoRunning && stableTicks < 2 && guard < 10) {
                    Thread.sleep(115L); guard++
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
                drawLatch.await(120L, TimeUnit.MILLISECONDS)
                Thread.sleep(85L)
                setSettledHudSnapshot(getSnapshotCopy())
            }
        } finally {
            mainHandler.post { barView?.visibility = View.VISIBLE }
            busyWorker = false
        }
    }

    private fun runAutoLoop() {
        if (!autoRunning) return
        if (!busyWorker) executeSingleTap(isAuto = true)
    }

    private fun executeSingleTap(isAuto: Boolean) {
        val acc = TileAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (TileAuto v1.0)!")
            autoRunning = false
            mainHandler.post { btnAuto?.text = "▶ AUTO" }
            updateKeepScreenOn()
            return
        }

        busyWorker = true
        Thread {
            var nextDelay = cfg.tapDelayMs
            try {
                val snap = if (isAuto) captureStableCleanSnapshot() else captureCleanSnapshot(forceHideBar = false)
                if (snap == null) {
                    updateStatus("⏳ Đang chờ khung hình game...")
                    nextDelay = 450L
                    return@Thread
                }

                syncFramesIfNeeded(snap)
                val scan = TileSolver.scanScreen(snap, cfg)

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
                            tapLatch.await(700L, TimeUnit.MILLISECONDS)
                            snap.recycle()
                            nextDelay = 2000L
                            return@Thread
                        }
                    }
                    snap.recycle()
                    updateStatus("⏳ Không thấy thẻ sáng (chờ qua màn / popup)...")
                    nextDelay = 1000L
                    return@Thread
                }
                emptyBoardTicks = 0
                snap.recycle()

                var mv = TileSolver.findBestTap(scan, cfg, failedTaps)
                if (mv.tile == null && !mv.dangerStop && failedTaps.isNotEmpty()) {
                    failedTaps.clear()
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
                    nextDelay = 900L
                    return@Thread
                }

                if (cfg.hudEnabled) {
                    mainHandler.post {
                        hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, scan, mv, if (isAuto) "AUTO" else "1 NƯỚC")
                        hudView?.visibility = View.VISIBLE
                    }
                    Thread.sleep(if (isAuto) 75L else 170L)
                    mainHandler.post { hudView?.visibility = View.GONE }
                    Thread.sleep(30L)
                }

                val tapLatch = CountDownLatch(1)
                mainHandler.post {
                    val ok = acc.performTap(target.cx, target.cy) { tapLatch.countDown() }
                    if (!ok) tapLatch.countDown()
                }
                tapLatch.await(1200L, TimeUnit.MILLISECONDS)

                Thread.sleep(cfg.tapDelayMs.coerceAtLeast(220L))

                val afterSnap = captureCleanSnapshot(forceHideBar = false)
                if (afterSnap != null) {
                    val afterScan = TileSolver.scanScreen(afterSnap, cfg)
                    val nextMv = TileSolver.findBestTap(afterScan, cfg)
                    afterSnap.recycle()

                    val boardChanged = afterScan.boardTiles.size != scan.boardTiles.size ||
                        afterScan.trayTiles.size != scan.trayTiles.size ||
                        afterScan.boardTiles.none {
                            abs(it.cx - target.cx) < 16f && abs(it.cy - target.cy) < 16f
                        }

                    if (boardChanged) {
                        failedTaps.clear()
                        updateStatus("✅ ${mv.reason} | Khay:${afterScan.trayTiles.size}/7")
                        if (!isAuto && cfg.hudEnabled) {
                            mainHandler.post {
                                hudView?.updateAnalysis(cfg.boardRect, cfg.trayRect, afterScan, nextMv, "TIẾP")
                                hudView?.visibility = View.VISIBLE
                            }
                        }
                        nextDelay = 95L
                    } else {
                        failedTaps.add(Pair((target.cx / 28f).toInt(), (target.cy / 28f).toInt()))
                        updateStatus("↺ Thẻ không phản hồi — chuyển sang thẻ khác...")
                        nextDelay = 160L
                    }
                } else {
                    updateStatus("TileAuto [${TileAutoService.lastResult}] ${mv.reason}")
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

# 10. MainActivity.kt — Màn hình cấp quyền & tinh chỉnh ngưỡng gom nhóm + tốc độ bấm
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

        val scroll = ScrollView(this).apply { setBackgroundColor(Color.rgb(14, 20, 26)) }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(42, 56, 42, 64)
        }

        fun titleText(s: String) = TextView(this).apply {
            text = s; textSize = 20f; setTextColor(Color.rgb(120, 250, 175)); setPadding(0, 0, 0, 12)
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

        root.addView(titleText("🍓 TILE AUTO v1.0 • MATCH-3 AI"))

        tvOverlayStatus = labelText("1. Quyền nổi Overlay: ...")
        root.addView(tvOverlayStatus)
        root.addView(styledBtn("Mở Cài Đặt Quyền Overlay", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        })

        tvAccStatus = labelText("2. Dịch vụ Hỗ trợ (TileAuto v1.0): ...")
        root.addView(tvAccStatus)
        root.addView(styledBtn("Mở Cài Đặt Dịch Vụ Hỗ Trợ", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        })

        val cbSafe = CheckBox(this).apply {
            text = "🛡 Tự dừng an toàn khi khay 6/7 mà không có cặp ăn"
            isChecked = cfg.safeStopAtSix
            setTextColor(Color.rgb(120, 250, 175)); textSize = 14f; setPadding(0, 14, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.safeStopAtSix = c }
        }
        root.addView(cbSafe)

        val cbAutoNext = CheckBox(this).apply {
            text = "⏭ Tự bấm nút Next / Qua màn khi dọn sạch bàn"
            isChecked = cfg.autoNextLevel
            setTextColor(Color.rgb(255, 225, 110)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.autoNextLevel = c }
        }
        root.addView(cbAutoNext)

        val cbAutoSync = CheckBox(this).apply {
            text = "🔄 Tự bám khung ngầm (TẮT để khóa cứng khung tay)"
            isChecked = cfg.autoSyncFrame
            setTextColor(Color.rgb(255, 195, 110)); textSize = 14f; setPadding(0, 6, 0, 12)
            setOnCheckedChangeListener { _, c -> cfg.autoSyncFrame = c }
        }
        root.addView(cbAutoSync)

        val tvThresh = labelText("Ngưỡng gom 2 hình giống nhau: ${"%.2f".format(cfg.matchThreshold)} (gộp nhầm -> GIẢM; tách nhầm -> TĂNG)")
        val sbThresh = SeekBar(this).apply {
            max = 30 // 0.12 -> 0.42
            progress = ((cfg.matchThreshold - 0.12f) * 100f).toInt().coerceIn(0, 30)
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

        val tvDelay = labelText("Độ trễ sau mỗi lần chạm thẻ: ${cfg.tapDelayMs} ms")
        val sbDelay = SeekBar(this).apply {
            max = 1000 // 200 -> 1200
            progress = (cfg.tapDelayMs - 200L).toInt().coerceIn(0, 1000)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 200L + p
                    cfg.tapDelayMs = v
                    tvDelay.text = "Độ trễ sau mỗi lần chạm thẻ: $v ms"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvDelay); root.addView(sbDelay)

        root.addView(styledBtn("🚀 BẬT TOOL OVERLAY TILE v1.0", Color.rgb(24, 155, 92)) {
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
        tvAccStatus.text = "2. Dịch vụ Hỗ trợ (TileAuto v1.0): " + if (hasAcc) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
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

echo "✅ Đã tạo xong toàn bộ mã nguồn TileAuto v1.0!"

