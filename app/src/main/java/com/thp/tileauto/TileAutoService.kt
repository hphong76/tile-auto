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
