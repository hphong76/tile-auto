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
