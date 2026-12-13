package com.thp.tileauto

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.View
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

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
        color = Color.argb(70, 120, 220, 255)
        style = Paint.Style.STROKE
        strokeWidth = 2.5f
    }
    private val xrayStrokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 3f
        pathEffect = DashPathEffect(floatArrayOf(10f, 8f), 0f)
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
    private val planLinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(210, 90, 245, 255)
        style = Paint.Style.STROKE
        strokeWidth = 6f
        strokeCap = Paint.Cap.ROUND
        pathEffect = DashPathEffect(floatArrayOf(18f, 12f), 0f)
    }
    private val stepCircleFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(18, 28, 44)
        style = Paint.Style.FILL
    }
    private val stepCircleStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(95, 255, 175)
        style = Paint.Style.STROKE
        strokeWidth = 4f
    }
    private val pillBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(228, 16, 22, 34)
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

        // 1. Vẽ lớp thẻ X-Ray bị đè bên dưới (~A, ~B nếu nhận diện được)
        for (lt in sc.lockedTiles) {
            val hasPred = lt.predictedGroupId >= 0
            val col = if (hasPred) palette[lt.predictedGroupId % palette.size] else Color.argb(145, 180, 195, 215)
            xrayStrokePaint.color = col
            canvas.drawRoundRect(lt.rect, 10f, 10f, xrayStrokePaint)
            if (hasPred) {
                val tag = "~${TileSolver.groupLabel(lt.predictedGroupId)}"
                val bx = lt.rect.right - 22f
                val by = lt.rect.top + 22f
                canvas.drawRoundRect(RectF(bx - 20f, by - 18f, bx + 20f, by + 6f), 7f, 7f, pillBgPaint)
                textPaint.color = col
                textPaint.textSize = 19f
                canvas.drawText(tag, bx, by, textPaint)
            }
        }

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

        // 2. Vẽ đường kế hoạch nhiều nước 1 -> 2 -> 3...
        val seq = move?.plannedSequence ?: emptyList()
        if (seq.size >= 2) {
            val path = Path()
            path.moveTo(seq[0].cx, seq[0].cy)
            for (i in 1 until seq.size) path.lineTo(seq[i].cx, seq[i].cy)
            canvas.drawPath(path, planLinePaint)

            // Mũi tên hướng cuối
            val pPrev = seq[seq.size - 2]
            val pLast = seq.last()
            val ang = atan2((pLast.cy - pPrev.cy).toDouble(), (pLast.cx - pPrev.cx).toDouble())
            val hLen = 22f
            val arr = Path().apply {
                moveTo(pLast.cx, pLast.cy)
                lineTo((pLast.cx - hLen * cos(ang - Math.PI / 6.0)).toFloat(), (pLast.cy - hLen * sin(ang - Math.PI / 6.0)).toFloat())
                lineTo((pLast.cx - hLen * cos(ang + Math.PI / 6.0)).toFloat(), (pLast.cy - hLen * sin(ang + Math.PI / 6.0)).toFloat())
                close()
            }
            stepCircleFill.color = Color.rgb(90, 245, 255)
            canvas.drawPath(arr, stepCircleFill)
            stepCircleFill.color = Color.rgb(18, 28, 44)
        }

        for (i in seq.indices) {
            val t = seq[i]
            val cx = t.rect.right - 22f
            val cy = t.rect.bottom - 22f
            stepCircleStroke.color = if (i == 0) Color.rgb(95, 255, 165) else Color.rgb(255, 220, 85)
            canvas.drawCircle(cx, cy, 18f, stepCircleFill)
            canvas.drawCircle(cx, cy, 18f, stepCircleStroke)
            textPaint.color = if (i == 0) Color.rgb(110, 255, 180) else Color.rgb(255, 230, 100)
            textPaint.textSize = 21f
            canvas.drawText("${i + 1}", cx, cy + 7f, textPaint)
        }

        // 3. Thanh chú thích phía trên khay 7 ô
        val xrayCount = sc.lockedTiles.count { it.predictedGroupId >= 0 }
        val reason = move?.reason ?: "Bàn:${sc.boardTiles.size} | Khay:${sc.trayTiles.size}/7"
        val xrayTag = if (xrayCount > 0) " • 👁$xrayCount" else ""
        val legend = "${if (banner.isNotEmpty()) "$banner | " else ""}Khay:${sc.trayTiles.size}/7$xrayTag • $reason"
        textPaint.textSize = 21f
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
