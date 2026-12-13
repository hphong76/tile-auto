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
