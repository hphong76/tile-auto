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
