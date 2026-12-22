package com.schuly.app.widgets

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** What a bitmap needs to be drawn in the colours of the current theme. */
class Ink(val night: Boolean, val accent: Int) {
    val text = pick(0xFF111216, 0xFFF1F2F4)
    val sub = pick(0xFF6B7280, 0xFF9CA1AB)
    val line = pick(0xFFD9DADF, 0xFF3A3D45)
    val dash = pick(0xFF9A9FA8, 0xFF6B707A)
    val good = pick(0xFF00884B, 0xFF4ADE80)
    val warn = pick(0xFFB77610, 0xFFFBBF24)
    val bad = pick(0xFFDE2024, 0xFFF87171)
    val ok = pick(0xFF484848, 0xFFD3D6DC)
    val goodBg = pick(0xFFD5F9E0, 0xFF12291C)
    val warnBg = pick(0xFFFFF0C5, 0xFF30260D)
    val badBg = pick(0xFFFFE5E1, 0xFF351A1C)
    val okBg = pick(0xFFF1F2F4, 0xFF1C1E24)

    private fun pick(light: Long, dark: Long) = (if (night) dark else light).toInt()

    fun tone(t: Tone) = when (t) { Tone.GOOD -> good; Tone.WARN -> warn; Tone.BAD -> bad; Tone.OK -> ok }
    fun toneBg(t: Tone) = when (t) { Tone.GOOD -> goodBg; Tone.WARN -> warnBg; Tone.BAD -> badBg; Tone.OK -> okBg }

    companion object {
        fun of(context: Context, snapshot: Snapshot): Ink {
            val night = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            return Ink(night, if (night) snapshot.accentDark else snapshot.accentLight)
        }
    }
}

/** The widgets' charts, drawn as bitmaps in Geist at the widget's size and the screen's density. */
object Charts {
    private val faces = HashMap<String, Typeface>()

    /** Geist from the Flutter assets; the system font when the file is not there. */
    fun geist(context: Context, weight: String): Typeface = faces.getOrPut(weight) {
        try {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Geist-$weight.ttf")
        } catch (e: Exception) {
            Typeface.DEFAULT
        }
    }

    private fun paint(color: Int, face: Typeface? = null, size: Float = 0f, spacing: Float = 0f) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        if (face != null) typeface = face
        if (size > 0) textSize = size
        letterSpacing = spacing
    }

    private fun bitmap(context: Context, wDp: Float, hDp: Float): Pair<Bitmap, Float> {
        val d = context.resources.displayMetrics.density
        return Bitmap.createBitmap(max(1, (wDp * d).toInt()), max(1, (hDp * d).toInt()), Bitmap.Config.ARGB_8888) to d
    }

    /** A big tight number such as the semester average; the bitmap fits the text. */
    fun number(context: Context, text: String, sizeDp: Float, color: Int): Bitmap {
        val d = context.resources.displayMetrics.density
        val p = paint(color, geist(context, "SemiBold"), sizeDp * d, -0.04f)
        val w = p.measureText(text) + 2 * d
        val fm = p.fontMetrics
        val bmp = Bitmap.createBitmap(max(1, w.toInt()), max(1, (fm.descent - fm.ascent).toInt()), Bitmap.Config.ARGB_8888)
        Canvas(bmp).drawText(text, 0f, -fm.ascent, p)
        return bmp
    }

    /** The average's course as a line with a dot on the newest value. */
    fun sparkline(context: Context, trend: List<Double>, wDp: Float, hDp: Float, color: Int): Bitmap {
        val (bmp, d) = bitmap(context, wDp, hDp)
        if (trend.size < 2) return bmp
        val c = Canvas(bmp)
        val pad = 4 * d
        val lo = trend.min(); val hi = trend.max()
        val span = max(hi - lo, 0.5)
        val mid = (hi + lo) / 2
        fun x(i: Int) = pad + (bmp.width - 2 * pad) * i / (trend.size - 1)
        fun y(v: Double) = (bmp.height / 2f - ((v - mid) / span).toFloat() * (bmp.height - 2 * pad)).coerceIn(pad, bmp.height - pad)
        val path = Path()
        trend.forEachIndexed { i, v -> if (i == 0) path.moveTo(x(i), y(v)) else path.lineTo(x(i), y(v)) }
        val line = paint(color).apply { style = Paint.Style.STROKE; strokeWidth = 2 * d; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
        c.drawPath(path, line)
        c.drawCircle(x(trend.size - 1), y(trend.last()), 3.2f * d, paint(color))
        return bmp
    }

    /** A grade in its pill: the tone's background, its colour for the number. */
    fun pill(context: Context, text: String, t: Tone, ink: Ink, heightDp: Float = 24f): Bitmap {
        val d = context.resources.displayMetrics.density
        val p = paint(ink.tone(t), geist(context, "SemiBold"), heightDp * 0.5f * d)
        val w = p.measureText(text) + heightDp * 0.8f * d
        val bmp = Bitmap.createBitmap(max(1, w.toInt()), max(1, (heightDp * d).toInt()), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.drawRoundRect(RectF(0f, 0f, bmp.width.toFloat(), bmp.height.toFloat()), bmp.height * 0.36f, bmp.height * 0.36f, paint(ink.toneBg(t)))
        val fm = p.fontMetrics
        c.drawText(text, (bmp.width - p.measureText(text)) / 2, (bmp.height - (fm.descent + fm.ascent)) / 2, p)
        return bmp
    }

    /**
     * The app's signature chart: a row per subject with its name and grade pill, a line shared by all rows that runs from 3 (or lower) to 6
     * and is red below 4, a dot per grade sized by its weight, a tick for the average and the dashed line at 4 through everything.
     */
    fun gradeChart(context: Context, subjects: List<Subject>, wDp: Float, hDp: Float, ink: Ink, compact: Boolean = false): Bitmap {
        val (bmp, d) = bitmap(context, wDp, hDp)
        val c = Canvas(bmp)
        val all = subjects.flatMap { s -> listOfNotNull(s.exact, s.grade) + s.dots.map { it.score } }
        val start = scaleStart(all)
        val axisH = 14 * d
        val rowH = (if (compact) 38 else 40) * d
        val rows = min(subjects.size, max(1, ((bmp.height - axisH) / rowH).toInt()))
        val rh = (bmp.height - axisH) / rows
        val padX = 2 * d
        val x0 = padX + 6 * d
        val x1 = bmp.width - padX - 6 * d
        fun gx(g: Double) = x0 + (x1 - x0) * scaleAt(g, start)

        val dashed = paint(ink.dash).apply { style = Paint.Style.STROKE; strokeWidth = 1 * d; pathEffect = DashPathEffect(floatArrayOf(3 * d, 3 * d), 0f) }
        c.drawLine(gx(4.0), 2 * d, gx(4.0), rows * rh, dashed)

        val name = paint(ink.text, geist(context, "Medium"), (if (compact) 11.5f else 12.5f) * d)
        val rail = paint(ink.line).apply { style = Paint.Style.STROKE; strokeWidth = 2 * d; strokeCap = Paint.Cap.ROUND }
        val fail = paint(ink.bad).apply { style = Paint.Style.STROKE; strokeWidth = 2 * d; strokeCap = Paint.Cap.ROUND }
        val tick = paint(ink.text).apply { style = Paint.Style.STROKE; strokeWidth = 3f * d; strokeCap = Paint.Cap.ROUND }

        for (i in 0 until rows) {
            val s = subjects[i]
            val top = i * rh
            val ly = top + rh - 11 * d
            // The name makes room for the pill and is cut with an ellipsis where it would run into it.
            val g = s.grade ?: s.exact
            val pillBmp = g?.let { pill(context, gradeLabel(it), tone(it), ink, if (compact) 17f else 20f) }
            val maxName = bmp.width - padX - (pillBmp?.width ?: 0) - 14 * d
            var label = s.name
            while (label.length > 1 && name.measureText(label) > maxName) label = label.dropLast(1)
            if (label != s.name) label = label.trimEnd() + "…"
            c.drawText(label, padX, top + 15 * d, name)
            if (pillBmp != null) c.drawBitmap(pillBmp, bmp.width - padX - pillBmp.width, top + 2 * d, null)

            c.drawLine(x0, ly, x1, ly, rail)
            if (start < 4) c.drawLine(x0, ly, gx(4.0), ly, fail)

            // The average stands behind the dots and looks out above and below them.
            if (s.dots.size > 1) s.exact?.let { e -> c.drawLine(gx(e), ly - 12 * d, gx(e), ly + 12 * d, tick) }
            val xs = s.dots.map { gx(it.score) }
            val levels = dotLevels(xs, 9 * d)
            s.dots.forEachIndexed { k, dot ->
                val r = dotRadius(dot.weight) * d * 0.8f
                c.drawCircle(xs[k], ly + levels[k] * 5.5f * d, r, paint(ink.tone(tone(dot.score))))
            }
        }

        val axis = paint(ink.sub, geist(context, "Medium"), 9.5f * d)
        for (g in start..6) {
            val t = g.toString()
            c.drawText(t, gx(g.toDouble()) - axis.measureText(t) / 2, bmp.height - 2 * d, axis)
        }
        return bmp
    }

    /** How far each dot moves off the line so equal grades stay countable: the app's dotLevels. */
    fun dotLevels(xs: List<Float>, gap: Float): List<Int> {
        val order = intArrayOf(0, -1, 1, -2, 2)
        val placed = ArrayList<Pair<Float, Int>>()
        val out = IntArray(xs.size)
        for (i in xs.indices.sortedBy { xs[it] }) {
            val near = placed.filter { abs(it.first - xs[i]) < gap }.map { it.second }.toSet()
            val level = order.firstOrNull { it !in near } ?: 0
            placed += xs[i] to level
            out[i] = level
        }
        return out.toList()
    }
}

/** The four shortcuts of the quick actions and the student ID widget. */
enum class Shortcut(val path: String) {
    STUDENT_ID("studentId"), AUTHENTICATOR("authenticator"), REPORT_ABSENCE("reportAbsence"), TIMETABLE("timetable");

    companion object {
        fun of(key: String?) = values().firstOrNull { it.name == key } ?: STUDENT_ID
    }
}

/** Plain line icons in the style of the app's Lucide ones. */
object Glyphs {
    fun draw(context: Context, which: Shortcut, sizeDp: Float, color: Int): Bitmap {
        val d = context.resources.displayMetrics.density
        val px = (sizeDp * d).toInt()
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val u = px / 24f
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color; style = Paint.Style.STROKE; strokeWidth = 1.8f * u; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND }
        when (which) {
            Shortcut.STUDENT_ID -> {
                c.drawRoundRect(RectF(2 * u, 4 * u, 22 * u, 20 * u), 3 * u, 3 * u, p)
                c.drawCircle(8.5f * u, 11 * u, 2.2f * u, p)
                c.drawLine(5.5f * u, 16 * u, 11.5f * u, 16 * u, p)
                c.drawLine(15 * u, 10 * u, 19 * u, 10 * u, p)
                c.drawLine(15 * u, 14 * u, 19 * u, 14 * u, p)
            }
            Shortcut.AUTHENTICATOR -> {
                c.drawRoundRect(RectF(4.5f * u, 10.5f * u, 19.5f * u, 21 * u), 3 * u, 3 * u, p)
                c.drawArc(RectF(7.5f * u, 2.5f * u, 16.5f * u, 15 * u), 180f, 180f, false, p)
                c.drawLine(12 * u, 14.5f * u, 12 * u, 17.5f * u, p)
            }
            Shortcut.REPORT_ABSENCE -> {
                c.drawCircle(9 * u, 8 * u, 4 * u, p)
                c.drawArc(RectF(2 * u, 14 * u, 16 * u, 30 * u), 200f, 140f, false, p)
                c.drawLine(17.5f * u, 9 * u, 22 * u, 13.5f * u, p)
                c.drawLine(22 * u, 9 * u, 17.5f * u, 13.5f * u, p)
            }
            Shortcut.TIMETABLE -> {
                c.drawRoundRect(RectF(3 * u, 4.5f * u, 21 * u, 21 * u), 3 * u, 3 * u, p)
                c.drawLine(3 * u, 10 * u, 21 * u, 10 * u, p)
                c.drawLine(8 * u, 2.5f * u, 8 * u, 6.5f * u, p)
                c.drawLine(16 * u, 2.5f * u, 16 * u, 6.5f * u, p)
            }
        }
        return bmp
    }
}
