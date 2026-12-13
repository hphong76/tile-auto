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
