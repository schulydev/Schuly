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
    val card = pick(0xFFFFFFFF, 0xFF111216)
    val input = pick(0xFFD4D4D4, 0x26FFFFFF)
    val cardTop = pick(0xFFF7F7F7, 0xFF1D2027)
    val cardBottom = pick(0xFFEAEAEA, 0xFF0E0F13)
    val hair = pick(0x1C111216, 0x1CF1F2F4)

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

/**
 * A picture made of one mask per colour. Each mask is tinted with a day/night colour when it is shown, so the system recolours the
 * picture the moment the theme switches, without the widget being drawn again.
 */
class Layers(context: Context, val wDp: Float, val hDp: Float) {
    val d = context.resources.displayMetrics.density
    val w = max(1, (wDp * d).toInt())
    val h = max(1, (hDp * d).toInt())
    private val maps = LinkedHashMap<Any, Pair<Bitmap, Canvas>>()

    /** The canvas of the layer for [key] (a [Tok], or [ACCENT]); layers stack in the order they are first used. */
    fun on(key: Any): Canvas = maps.getOrPut(key) { Bitmap.createBitmap(w, h, Bitmap.Config.ALPHA_8).let { it to Canvas(it) } }.second

    /** Takes [rect] out of every layer in [keys] that exists, so what is behind shows no more (the line behind a word or a dot). */
    fun erase(rect: RectF, vararg keys: Any) {
        for (k in keys) maps[k]?.second?.drawRect(rect, CLEAR)
    }

    fun eraseCircle(cx: Float, cy: Float, r: Float, vararg keys: Any) {
        for (k in keys) maps[k]?.second?.drawCircle(cx, cy, r, CLEAR)
    }

    fun each(block: (Any, Bitmap) -> Unit) = maps.forEach { (k, v) -> block(k, v.first) }

    fun entries(): List<Pair<Any, Bitmap>> = maps.map { it.key to it.value.first }

    /** A paint for a mask: white, with [alpha] as the strength of the colour it will be tinted with. */
    fun paint(alpha: Float = 1f): Paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = android.graphics.Color.argb((alpha * 255).toInt(), 255, 255, 255) }

    fun stroke(widthDp: Float, alpha: Float = 1f, round: Boolean = true): Paint = paint(alpha).apply { style = Paint.Style.STROKE; strokeWidth = widthDp * d; if (round) strokeCap = Paint.Cap.ROUND }

    fun text(face: Typeface, sizeDp: Float, alpha: Float = 1f, spacing: Float = 0f): Paint = paint(alpha).apply { typeface = face; textSize = sizeDp * d; letterSpacing = spacing }

    companion object {
        val ACCENT = Any()
        private val CLEAR = Paint().apply { xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.CLEAR) }
    }
}

/** The widgets' charts, drawn in Geist at the widget's size and the screen's density, as [Layers]. */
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

    private fun fg(t: Tone) = when (t) { Tone.GOOD -> Pal.good; Tone.WARN -> Pal.warn; Tone.BAD -> Pal.bad; Tone.OK -> Pal.ok }
    private fun bg(t: Tone) = when (t) { Tone.GOOD -> Pal.goodBg; Tone.WARN -> Pal.warnBg; Tone.BAD -> Pal.badBg; Tone.OK -> Pal.okBg }

    /** A big tight number such as the semester average; the picture fits the text. */
    fun number(context: Context, text: String, sizeDp: Float, tok: Tok = Pal.text): Layers {
        val d = context.resources.displayMetrics.density
        val probe = Paint().apply { typeface = geist(context, "SemiBold"); textSize = sizeDp * d; letterSpacing = -0.04f }
        val fm = probe.fontMetrics
        val l = Layers(context, (probe.measureText(text) + 2 * d) / d, (fm.descent - fm.ascent) / d)
        l.on(tok).drawText(text, 0f, -fm.ascent, l.text(geist(context, "SemiBold"), sizeDp, 1f, -0.04f))
        return l
    }

    /** The average's course as the app draws it: a smooth line with a soft fill below and a dot on the newest value. */
    fun sparkline(context: Context, trend: List<Double>, wDp: Float, hDp: Float): Layers {
        val l = Layers(context, wDp, hDp)
        if (trend.size < 2) return l
        val c = l.on(Layers.ACCENT)
        val d = l.d
        val inset = 5 * d
        val low = trend.min(); val high = trend.max()
        // Half a grade is the least the height stands for, so a flat semester looks flat.
        val range = (high - low).coerceIn(0.5, 5.0)
        val base = (high + low - range) / 2
        fun x(i: Int) = inset + i.toFloat() / (trend.size - 1) * (l.w - 2 * inset)
        fun y(i: Int) = (l.h - inset - ((trend[i] - base) / range).toFloat() * (l.h - 2 * inset))
        val path = Path().apply {
            moveTo(x(0), y(0))
            for (i in 1 until trend.size) {
                val mid = (x(i - 1) + x(i)) / 2
                cubicTo(mid, y(i - 1), mid, y(i), x(i), y(i))
            }
        }
        val area = Path(path).apply { lineTo(x(trend.size - 1), l.h.toFloat()); lineTo(x(0), l.h.toFloat()); close() }
        val fill = l.paint().apply { shader = android.graphics.LinearGradient(0f, 0f, 0f, l.h.toFloat(), 0x38FFFFFF, 0x00FFFFFF, android.graphics.Shader.TileMode.CLAMP) }
        c.drawPath(area, fill)
        c.drawPath(path, l.stroke(2f))
        c.drawCircle(x(trend.size - 1), y(trend.size - 1), 3.5f * d, l.paint())
        return l
    }

    /** A grade in its pill: the tone's background, its colour for the number. */
    fun pill(context: Context, text: String, t: Tone, heightDp: Float = 24f): Layers {
        val d = context.resources.displayMetrics.density
        val probe = Paint().apply { typeface = geist(context, "SemiBold"); textSize = heightDp * 0.5f * d }
        val l = Layers(context, (probe.measureText(text) / d) + heightDp * 0.8f, heightDp)
        l.on(bg(t)).drawRoundRect(RectF(0f, 0f, l.w.toFloat(), l.h.toFloat()), l.h * 0.36f, l.h * 0.36f, l.paint())
        val p = l.text(geist(context, "SemiBold"), heightDp * 0.5f)
        val fm = p.fontMetrics
        l.on(fg(t)).drawText(text, (l.w - p.measureText(text)) / 2, (l.h - (fm.descent + fm.ascent)) / 2, p)
        return l
    }

    /**
     * The app's signature chart, as its grade card draws it: a row per subject with name, count and grade pill, a faint line shared by
     * all rows that is reddish below 4, a dot per grade sized by its weight, the average as a tick behind the dots, and the dashed line at
     * 4 behind everything, hidden under the words and the dots.
     */
    fun gradeChart(context: Context, subjects: List<Subject>, wDp: Float, hDp: Float, compact: Boolean = false): Layers {
        val l = Layers(context, wDp, hDp)
        val d = l.d
        val all = subjects.flatMap { s -> listOfNotNull(s.exact, s.grade) + s.dots.map { it.score } }
        val start = scaleStart(all)
        val axisH = 20 * d
        // The count and average below a name only when every subject still fits.
        val detailed = !compact && subjects.size * 52 * d <= l.h - axisH
        val rowH = (if (detailed) 52f else 40f) * d
        val rows = min(subjects.size, max(1, ((l.h - axisH) / rowH).toInt()))
        // Few subjects spread out a little, without stretching a row beyond what looks right.
        val rh = min((l.h - axisH) / rows, 64 * d)
        val top0 = ((l.h - axisH) - rows * rh) / 2
        val padX = 2 * d
        val x0 = padX + 6 * d
        val x1 = l.w - padX - 6 * d
        fun gx(g: Double) = x0 + (x1 - x0) * scaleAt(g, start)

        // Layers stack in the order they are first used: the pills' backgrounds, then the lines, the words and the dots over them.
        subjects.take(rows).mapNotNull { (it.grade ?: it.exact)?.let { g -> tone(g) } }.toSet().forEach { l.on(bg(it)) }
        l.on(Pal.text); l.on(Pal.bad); l.on(Pal.sub)
        l.on(Pal.sub).drawLine(gx(4.0), top0 + 2 * d, gx(4.0), top0 + rows * rh, l.stroke(1f, 0.45f, false).apply { pathEffect = DashPathEffect(floatArrayOf(3 * d, 4 * d), 0f) })

        val name = l.text(geist(context, "Medium"), if (compact) 11.5f else 13f)
        val detail = l.text(geist(context, "Regular"), 10f)
        val rail = l.stroke(1.5f, 0.11f, false)
        val fail = l.stroke(1.5f, 0.35f, false)
        val tick = l.stroke(3f)

        for (i in 0 until rows) {
            val s = subjects[i]
            val top = top0 + i * rh
            val ly = top + rh - (if (detailed) 12 else 11) * d
            val g = s.grade ?: s.exact
            val pill = g?.let { pill(context, gradeLabel(it), tone(it), if (compact) 17f else 21f) }
            val maxName = l.w - padX - (pill?.w ?: 0) - 14 * d
            var label = s.name
            while (label.length > 1 && name.measureText(label) > maxName) label = label.dropLast(1)
            if (label != s.name) label = label.trimEnd() + "\u2026"
            val graded = s.dots.size
            val sub = if (!detailed) null else context.resources.getQuantityString(com.schuly.app.R.plurals.w_grades_count, graded, graded) + (if (graded > 1 && s.exact != null) "  \u2300 " + String.format(java.util.Locale.ROOT, "%.2f", s.exact) else "")
            // The words sit on nothing but themselves: the line at 4 is taken out behind them.
            val nameY = top + 15 * d
            l.erase(RectF(padX - 1 * d, nameY - 14 * d, padX + name.measureText(label) + 6 * d, nameY + 5 * d), Pal.sub)
            l.on(Pal.text).drawText(label, padX, nameY, name)
            if (sub != null) {
                val subY = nameY + 13 * d
                l.erase(RectF(padX - 1 * d, subY - 10 * d, padX + detail.measureText(sub) + 6 * d, subY + 4 * d), Pal.sub)
                l.on(Pal.sub).drawText(sub, padX, subY, detail)
            }
            if (pill != null) {
                val ox = l.w - padX - pill.w
                val oy = top + 2 * d
                pill.each { key, bmp -> l.on(key).drawBitmap(bmp, ox, oy, Paint().apply { xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.SRC_OVER) }) }
            }

            l.on(Pal.text).drawLine(x0, ly, x1, ly, rail)
            if (start < 4) l.on(Pal.bad).drawLine(x0, ly, gx(4.0), ly, fail)
            if (s.dots.size > 1) s.exact?.let { e -> l.on(Pal.text).drawLine(gx(e), ly - 12 * d, gx(e), ly + 12 * d, tick) }
            val xs = s.dots.map { gx(it.score) }
            val levels = dotLevels(xs, 9 * d)
            s.dots.forEachIndexed { k, dot ->
                val r = dotRadius(dot.weight) * d * 0.62f
                val cy = ly + levels[k] * 4.5f * d
                l.eraseCircle(xs[k], cy, r + 1.5f * d, Pal.text, Pal.bad, Pal.sub)
                l.on(fg(tone(dot.score))).drawCircle(xs[k], cy, r, l.paint())
            }
            if (s.dots.isEmpty() && s.grade != null) {
                l.eraseCircle(gx(s.grade), ly, 6.5f * d, Pal.text, Pal.bad, Pal.sub)
                l.on(fg(tone(s.grade))).drawCircle(gx(s.grade), ly, 5f * d, l.paint())
            }
        }

        val axis = l.text(geist(context, "Medium"), 9.5f)
        val four = l.text(geist(context, "SemiBold"), 9.5f)
        for (g in start..6) {
            val t = g.toString()
            val p = if (g == 4) four else axis
            l.on(if (g == 4) Pal.text else Pal.sub).drawText(t, gx(g.toDouble()) - p.measureText(t) / 2, l.h - 4 * d, p)
        }
        return l
    }

    /** The app's card face: its diagonal gradient, the hairline, the accent's soft light in the top right corner, and the texts on it. */
    fun idFace(context: Context, wDp: Float, hDp: Float, label: String, year: String, name: String?, school: String?, nameSp: Float): Layers {
        val l = Layers(context, wDp, hDp)
        val d = l.d
        val w = l.w.toFloat(); val h = l.h.toFloat()
        val r = 22 * d
        val clip = Path().apply { addRoundRect(RectF(0f, 0f, w, h), r, r, Path.Direction.CW) }
        // The gradient from the card's top colour to its bottom colour: the bottom colour fades in over the top one.
        l.on(Pal.idTop).apply { save(); clipPath(clip); drawRect(0f, 0f, w, h, l.paint()); restore() }
        l.on(Pal.idBottom).apply {
            save(); clipPath(clip)
            drawRect(0f, 0f, w, h, l.paint().apply { shader = android.graphics.LinearGradient(0f, 0f, w, h, 0x00FFFFFF, 0xFFFFFFFF.toInt(), android.graphics.Shader.TileMode.CLAMP) })
            restore()
        }
        l.on(Layers.ACCENT).apply {
            save(); clipPath(clip)
            drawRect(0f, 0f, w, h, l.paint().apply { shader = android.graphics.RadialGradient(w - 60 * d, 20 * d, 150 * d, 0x29FFFFFF, 0x00FFFFFF, android.graphics.Shader.TileMode.CLAMP) })
            restore()
        }
        l.on(Pal.text).drawRoundRect(RectF(0.5f * d, 0.5f * d, w - 0.5f * d, h - 0.5f * d), r, r, l.stroke(1f, 0.16f, false))
        val pad = 14 * d
        val cap = l.text(geist(context, "Medium"), 9f, 1f, 0.1f)
        val yr = l.text(geist(context, "Medium"), 11f)
        l.on(Pal.sub).drawText(label, pad, pad + 8 * d, cap)
        // The year goes where it does not run into the label.
        if (pad + cap.measureText(label) + 10 * d < w - pad - yr.measureText(year)) l.on(Pal.sub).drawText(year, w - pad - yr.measureText(year), pad + 9 * d, yr)
        if (name != null) {
            val np = l.text(geist(context, "SemiBold"), nameSp, 1f, -0.02f)
            var line: String = name
            while (line.length > 1 && np.measureText(line) > w - 2 * pad) line = line.dropLast(1)
            val sp = l.text(geist(context, "Regular"), 12f)
            var sc = school ?: ""
            while (sc.length > 1 && sp.measureText(sc) > w - 2 * pad) sc = sc.dropLast(1)
            val bottom = h - pad
            if (sc.isNotEmpty()) l.on(Pal.sub).drawText(sc, pad, bottom - 2 * d, sp)
            l.on(Pal.text).drawText(line, pad, bottom - (if (sc.isNotEmpty()) 20 else 2) * d, np)
        }
        return l
    }

    /** The rail of the app's timeline for one row: the line through the row and its marker (ring, diamond, or the running lesson's dot). */
    enum class Marker { RING, DIAMOND, RUNNING, NONE }

    fun rail(context: Context, hDp: Float, marker: Marker, markerDp: Float, first: Boolean, last: Boolean, dim: Boolean, progress: Float): Layers {
        val l = Layers(context, 16f, hDp)
        val d = l.d
        val cx = l.w / 2f
        val my = markerDp * d
        val topY = if (first) my else 0f
        val botY = if (last) my else l.h.toFloat()
        l.on(Pal.text).drawLine(cx, topY, cx, botY, l.stroke(1.5f, 0.11f, false))
        val a = if (dim) 0.4f else 1f
        when (marker) {
            Marker.RING -> {
                l.eraseCircle(cx, my, 4.5f * d, Pal.text)
                l.on(Pal.sub).drawCircle(cx, my, 3.6f * d, l.stroke(1.6f, a, false))
            }
            Marker.DIAMOND -> {
                val p = Path().apply { moveTo(cx, my - 3.5f * d); lineTo(cx + 3.5f * d, my); lineTo(cx, my + 3.5f * d); lineTo(cx - 3.5f * d, my); close() }
                l.on(Pal.sub).drawPath(p, l.paint(a))
            }
            Marker.RUNNING -> {
                val pad = 10 * d
                val y = pad + progress * (l.h - 2 * pad)
                val c = l.on(Layers.ACCENT)
                c.drawLine(cx, 0f, cx, y, l.stroke(2f, 1f, false))
                c.drawCircle(cx, y, 8f * d, l.paint(0.16f))
                c.drawCircle(cx, y, 5f * d, l.paint())
            }
            Marker.NONE -> {}
        }
        return l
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
    /** The icon as a mask to tint (in widgets). */
    fun layers(context: Context, which: Shortcut, sizeDp: Float): Layers {
        val l = Layers(context, sizeDp, sizeDp)
        drawOn(l.on(Pal.text), which, l.w, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFFFFFFF.toInt() })
        return l
    }

    /** The icon in one colour (for views). */
    fun bitmap(context: Context, which: Shortcut, sizeDp: Float, color: Int): Bitmap {
        val px = (sizeDp * context.resources.displayMetrics.density).toInt()
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        drawOn(Canvas(bmp), which, px, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color })
        return bmp
    }

    private fun drawOn(c: Canvas, which: Shortcut, px: Int, p: Paint) {
        val u = px / 24f
        p.style = Paint.Style.STROKE; p.strokeWidth = 1.8f * u; p.strokeCap = Paint.Cap.ROUND; p.strokeJoin = Paint.Join.ROUND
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
    }
}
