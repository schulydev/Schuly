package com.schuly.app.widgets

import android.graphics.Path
import com.schuly.app.R
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/** The average on its own, with its course, the newest grades, every subject on the grade line, or one of them. */
fun paintGrades(p: Pen, s: Scene): String {
    val g = s.snapshot
    val subjects = g.subjects.filter { s.config.subjects.isEmpty() || it.name in s.config.subjects }
    if (g.average == null && g.subjects.isEmpty()) p.nothing(s.s(R.string.w_no_grades))
    else when (s.config.view) {
        "average" -> average(p, s)
        "graph" -> averageGraph(p, s, 0f, p.w)
        "newest" -> newest(p, s, 0f)
        "subjects" -> subjects(p, s, subjects)
        "subject" -> subject(p, s, g.subjects.firstOrNull { it.name == s.config.subject } ?: g.subjects.first())
        else -> when {
            p.room == Room.TINY -> average(p, s)
            p.h >= 230 -> subjects(p, s, subjects)
            p.w >= 260 && g.newest.isNotEmpty() -> { val left = p.w * 0.42f; averageGraph(p, s, 0f, left); newest(p, s, left) }
            else -> averageGraph(p, s, 0f, p.w)
        }
    }
    return "grades"
}

private fun Scene.averageText(): String? = snapshot.average?.let { if (config.decimals == 2) String.format(java.util.Locale.ROOT, "%.2f", it) else oneDecimal(it) }

/** Digits this large are measured by their height, not their line: a digit is 0.71 of the size tall. */
private const val DIGIT = 0.71f

private fun Pen.numberSize(text: String, width: Float, height: Float, most: Float) = min(most, min(height / DIGIT, width / measure(text, 100f, SEMI) * 100f))

/** Without a semester average (a school that has none) the views show the newest grade. */
private fun average(p: Pen, s: Scene) {
    val text = s.averageText() ?: return newest(p, s, 0f)
    val pad = p.pad
    if (p.room == Room.BAR && (p.w >= 230 || !s.config.label)) {
        val size = p.numberSize(text, p.w - 2 * pad, p.h - 2 * pad, 64f)
        val base = (p.h + size * DIGIT) / 2
        val wide = p.text(text, pad, base, size, face = SEMI)
        if (s.config.label && p.w - pad * 2 - wide > 60) p.text(s.s(R.string.w_average), pad + wide + 10, base, 14f, Tok.SUB, MEDIUM, p.w - 2 * pad - wide - 10)
        return
    }
    val top = if (s.config.label) p.label(s.s(R.string.w_average)) else pad
    val size = p.numberSize(text, p.w - 2 * pad, p.h - pad - top, 104f)
    // Without the word there is nothing to line up with, so the number takes the middle.
    if (s.config.label) p.text(text, pad - size * 0.03f, p.h - pad, size, face = SEMI) else p.text(text, p.w / 2, (p.h + size * DIGIT) / 2, size, face = SEMI, align = 0.5f)
}

private fun averageGraph(p: Pen, s: Scene, x: Float, w: Float) {
    val text = s.averageText()
    val trend = s.snapshot.trend
    if (text == null || trend.size < 2) return if (x == 0f && w == p.w) average(p, s) else Unit
    val pad = p.pad
    val whole = w == p.w
    if (p.room == Room.BAR && w > p.h * 1.35f) {
        val label = s.config.label
        val top = if (label) p.label(s.s(R.string.w_average), width = w - 2 * pad) else pad
        val size = p.numberSize(text, w * 0.42f - pad, p.h - pad - top, 56f)
        val base = if (label) p.h - pad else (p.h + size * DIGIT) / 2
        val wide = p.text(text, pad - size * 0.03f, base, size, face = SEMI)
        val from = pad + wide + 12
        graph(p, trend, from, pad + (if (label && from < pad + p.measure(s.s(R.string.w_average), 12f, MEDIUM) + 6) 16 else 2), w - from - (if (whole) pad else 6f), p.h - pad - (pad + 2), null)
        return
    }
    val top = if (s.config.label && p.h >= 84) p.label(s.s(R.string.w_average), width = w - 2 * pad) else pad
    val free = p.h - top
    val size = p.numberSize(text, w - 2 * pad, free * 0.42f, 76f)
    p.text(text, pad - size * 0.03f, top + 2 + size * DIGIT, size, face = SEMI)
    val g0 = top + size * DIGIT + 12
    // The course runs to the edges and its colour to the bottom of the card.
    graph(p, trend, if (whole) 0f else pad, g0, if (whole) w else w - pad - 6, p.h - g0 - free * 0.12f - 4, p.h)
}

/** The average's course: a smooth line with a soft fill below and a dot on the newest value. [floor] is where the fill ends. */
private fun graph(p: Pen, trend: List<Double>, x: Float, y: Float, w: Float, h: Float, floor: Float?) {
    if (w < 24 || h < 8) return
    val low = trend.min(); val high = trend.max()
    // Half a grade is the least the height stands for, so a flat semester looks flat.
    val range = max(high - low, 0.5)
    val base = (high + low - range) / 2
    val bleed = floor != null && x == 0f
    val last = x + w - (if (bleed) p.pad + 2 else 4f)
    fun gx(i: Int) = x + (if (bleed) 0f else 2f) + i.toFloat() / (trend.size - 1) * (last - x - (if (bleed) 0f else 2f))
    fun gy(i: Int) = y + 4 + (1 - ((trend[i] - base) / range).toFloat()) * (h - 8)
    val path = Path().apply {
        moveTo(gx(0), gy(0))
        for (i in 1 until trend.size) { val mid = (gx(i - 1) + gx(i)) / 2; cubicTo(mid, gy(i - 1), mid, gy(i), gx(i), gy(i)) }
    }
    val end = floor ?: (y + h)
    p.fade(Tok.ACCENT, Path(path).apply { lineTo(gx(trend.size - 1), end); lineTo(gx(0), end); close() }, y, end, 0.26f)
    p.trace(Tok.ACCENT, path, 2.2f)
    p.dot(Tok.ACCENT, gx(trend.size - 1), gy(trend.size - 1), 4f)
}

/** The grade in its pill, right edge at [right]; returns its width. */
private fun pill(p: Pen, grade: Double, right: Float, middle: Float, h: Float = 22f): Float {
    val t = tone(grade)
    val text = gradeLabel(grade)
    val w = p.measure(text, h * 0.55f, SEMI) + h * 0.75f
    p.box(bg(t), right - w, middle - h / 2, w, h, h * 0.36f)
    p.text(text, right - w / 2, middle + h * 0.195f, h * 0.55f, fg(t), SEMI, align = 0.5f)
    return w
}

private fun newest(p: Pen, s: Scene, x: Float) {
    val list = s.snapshot.newest
    val pad = p.pad
    val left = x + (if (x > 0) 6 else 0) + pad
    val w = p.w - left - pad
    val first = list.firstOrNull() ?: return p.nothing(s.s(R.string.w_no_grades))
    if (p.w < ONE_WIDE) {
        // One grade, as large as its cell.
        val text = gradeLabel(first.score)
        val name = p.fit(first.subject.ifEmpty { first.title }, w, p.h * 0.36f, 13f, 9.5f)
        p.lines(name, left, pad - 2, Tok.SUB, MEDIUM)
        val size = p.numberSize(text, w, p.h - 2 * pad - name.height - 6, 64f)
        p.text(text, left - size * 0.03f, p.h - pad, size, fg(tone(first.score)), SEMI)
        return
    }
    val header = s.config.label && x == 0f && p.h >= ONE_HIGH
    val top = if (header) p.label(s.s(R.string.w_new_grades)) + 4 else pad - 2
    val room = p.h - top - pad + 4
    val rows = (room / 40f).toInt().coerceIn(1, list.size)
    val rh = min(room / rows, 50f)
    val start = if (header) top else (p.h - rows * rh) / 2
    list.take(rows).forEachIndexed { i, g ->
        val mid = start + i * rh + rh / 2
        val wide = pill(p, g.score, left + w, mid)
        val under = g.subject.isNotEmpty()
        p.text(g.title, left, mid + (if (under) -1.5f else 4.5f), 13f, Tok.TEXT, MEDIUM, w - wide - 8)
        if (under) p.text(g.subject, left, mid + 12.5f, 11f, Tok.SUB, width = w - wide - 8)
    }
}

/** The app's signature chart: a row per subject on one shared line, a dot per grade sized by its weight, the average as a tick. */
private fun subjects(p: Pen, s: Scene, list: List<Subject>) {
    val pad = p.pad
    if (list.isEmpty()) return p.nothing(s.s(R.string.w_no_grades))
    val start = scaleStart(list.flatMap { x -> listOfNotNull(x.exact, x.grade) + x.dots.map { it.score } })
    val x0 = pad + 4; val x1 = p.w - pad - 4
    fun gx(g: Double) = x0 + (x1 - x0) * scaleAt(g, start)
    if (p.h < 84 || (p.w < ONE_WIDE && p.h < ONE_HIGH)) {
        // Too small for names: the lines alone, which still show how it stands.
        val rows = ((p.h - 2 * pad) / 13f).toInt().coerceIn(1, list.size)
        val gap = (p.h - 2 * pad) / rows
        p.dashed(Tok.DIM, gx(4.0), pad, gx(4.0), p.h - pad, 0.8f)
        list.take(rows).forEachIndexed { i, x -> gradeLine(p, x, pad + gap * (i + 0.5f), x0, x1, start, 0.62f, false) }
        return
    }
    var top = pad
    val average = s.averageText()
    if (s.config.label && average != null && p.h >= 150) {
        val size = if (p.h >= 230 && p.w >= ONE_WIDE) 34f else 24f
        val wide = p.text(average, pad - 1, top + size * DIGIT, size, face = SEMI)
        p.text(s.s(R.string.w_average), pad + wide + 8, top + size * DIGIT, 12.5f, Tok.SUB, MEDIUM, p.w - 2 * pad - wide - 8)
        val from = pad + wide + 8 + p.measure(s.s(R.string.w_average), 12.5f, MEDIUM) + 16
        if (p.w >= 200 && s.snapshot.trend.size > 1) { val gw = min(110f, p.w - pad - from); graph(p, s.snapshot.trend, p.w - pad - gw, top - 2, gw, size * DIGIT + 6, null) }
        top += size * DIGIT + 14
    }
    val axis = if (p.h >= 150) 16f else 0f
    val space = p.h - top - pad - axis + 4
    val detailed = p.w >= 170 && list.size * 50 <= space
    val least = if (detailed) 50f else 37f
    val rows = (space / least).toInt().coerceIn(1, list.size)
    val rh = min(space / rows, least * 1.5f)
    val y0 = top + min((space - rows * rh) / 2, 8f)
    val bottom = y0 + rows * rh - 3
    p.dashed(Tok.DIM, gx(4.0), y0, gx(4.0), bottom, 0.8f)
    list.take(rows).forEachIndexed { i, x ->
        val y = y0 + i * rh
        val g = x.grade ?: x.exact
        val wide = g?.let { pill(p, it, p.w - pad, y + 10, if (p.w < 170) 17f else 19f) } ?: 0f
        val width = p.w - 2 * pad - wide - 8
        val name = p.cut(x.name, width, 12.5f, MEDIUM)
        p.erase(pad, y, p.measure(name, 12.5f, MEDIUM) + 5, 18f, Tok.DIM)
        p.text(name, pad, y + 13, 12.5f, Tok.TEXT, MEDIUM)
        if (detailed) {
            val n = x.dots.size
            val sub = s.context.resources.getQuantityString(R.plurals.w_grades_count, n, n) + (if (n > 1 && x.exact != null) "  ⌀ " + String.format(java.util.Locale.ROOT, "%.2f", x.exact) else "")
            p.erase(pad, y + 16, p.measure(sub, 10f) + 5, 12f, Tok.DIM)
            p.text(sub, pad, y + 25, 10f, Tok.SUB, width = width)
        }
        gradeLine(p, x, y + rh - 10, x0, x1, start, 0.66f, true)
    }
    if (axis > 0) for (g in start..6) p.text("$g", gx(g.toDouble()), p.h - pad + 2, 9.5f, if (g == 4) Tok.TEXT else Tok.SUB, if (g == 4) SEMI else MEDIUM, align = 0.5f)
}

/** One subject's line: reddish below 4, a dot per grade, and the average as a tick behind them. */
fun gradeLine(p: Pen, x: Subject, y: Float, x0: Float, x1: Float, start: Int, scale: Float, tick: Boolean) {
    fun gx(g: Double) = x0 + (x1 - x0) * scaleAt(g, start)
    p.eraseDot(gx(4.0), y, 1.5f, Tok.DIM)
    p.line(Tok.LINE, x0, y, x1, y)
    if (start < 4) p.line(Tok.BAD, x0, y, gx(4.0), y, 1.5f, 0.35f)
    val at = x.exact
    if (tick && at != null && x.dots.size > 1) p.line(Tok.TICK, gx(at), y - 11 * scale / 0.66f, gx(at), y + 8 * scale / 0.66f, 2.6f)
    val dots = x.dots.ifEmpty { listOfNotNull(x.grade).map { Dot(it, 1.0) } }
    val xs = dots.map { gx(it.score) }
    dotLevels(xs, 13f * scale).forEachIndexed { i, level ->
        val r = dotRadius(dots[i].weight) * scale
        val cy = y + level * 6.5f * scale
        p.eraseDot(xs[i], cy, r + 1.4f, Tok.TICK, Tok.BAD, Tok.LINE, Tok.DIM)
        p.dot(fg(tone(dots[i].score)), xs[i], cy, r)
    }
}

/** How far each dot moves off the line so equal grades stay countable, as in the app. */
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

/** One subject: its grade as the number, and its grades on the line. */
private fun subject(p: Pen, s: Scene, x: Subject) {
    val pad = p.pad
    val exact = x.exact ?: x.grade
    val text = when { exact == null -> "–"; s.config.decimals == 2 -> String.format(java.util.Locale.ROOT, "%.2f", exact); else -> oneDecimal(exact) }
    val tok = exact?.let { fg(tone(it)) } ?: Tok.TEXT
    val start = scaleStart(listOfNotNull(x.exact, x.grade) + x.dots.map { it.score })
    if (p.room == Room.BAR && p.w > p.h * 1.35f) {
        val size = p.numberSize(text, p.w * 0.4f - pad, p.h - 2 * pad, 52f)
        val wide = p.text(text, pad - 1, (p.h + size * DIGIT) / 2, size, tok, SEMI)
        val left = pad + wide + 16
        val name = p.fit(x.name, p.w - pad - left, 32f, 14f, 10f)
        val line = p.h >= 76
        val top = if (line) (p.h - name.height - 22) / 2 else (p.h - name.height) / 2
        p.lines(name, left, top)
        if (line) gradeLine(p, x, top + name.height + 14, left + 3, p.w - pad - 5, start, 0.72f, true)
        return
    }
    val name = p.fit(x.name, p.w - 2 * pad, p.h * 0.3f, if (p.w < ONE_WIDE) 13f else 16f, 7.5f)
    p.lines(name, pad, pad - 2, Tok.TEXT, SEMI)
    val scale = if (p.h >= ONE_HIGH) 1f else 0.6f
    val axis = if (p.h >= 170) 16f else 0f
    val y = p.h - pad - axis - 7 * scale
    val top = pad + name.height + 4
    val size = p.numberSize(text, p.w - 2 * pad, y - top - 25 * scale, 88f)
    p.text(text, pad - size * 0.03f, y - 23 * scale, size, tok, SEMI)
    val x0 = pad + 4; val x1 = p.w - pad - 4
    gradeLine(p, x, y, x0, x1, start, scale, true)
    if (axis > 0) for (g in start..6) p.text("$g", x0 + (x1 - x0) * scaleAt(g.toDouble(), start), p.h - pad + 2, 9.5f, if (g == 4) Tok.TEXT else Tok.SUB, if (g == 4) SEMI else MEDIUM, align = 0.5f)
}
