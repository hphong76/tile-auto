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
