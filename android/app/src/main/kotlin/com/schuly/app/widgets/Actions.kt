package com.schuly.app.widgets

import android.graphics.Path
import com.schuly.app.R
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** The actions this school offers. */
fun availableShortcuts(s: Snapshot): List<Shortcut> = Shortcut.entries.filter {
    when (it) {
        Shortcut.STUDENT_ID -> s.studentIdAvailable
        Shortcut.REPORT_ABSENCE, Shortcut.ABSENCES -> s.absencesAvailable
        Shortcut.DOCUMENTS -> s.documentsAvailable
        else -> true
    }
}

fun Scene.actionName(a: Shortcut): String = s(
    when (a) {
        Shortcut.STUDENT_ID -> R.string.w_action_id
        Shortcut.AUTHENTICATOR -> R.string.w_action_codes
        Shortcut.REPORT_ABSENCE -> R.string.w_action_report
        Shortcut.TIMETABLE -> R.string.w_action_timetable
        Shortcut.GRADES -> R.string.w_action_grades
        Shortcut.ABSENCES -> R.string.w_action_absences
        Shortcut.DOCUMENTS -> R.string.w_action_documents
        Shortcut.HOME -> R.string.w_action_home
    },
)

/** One action drawn as a little picture, or several as buttons, a cell each. */
fun paintActions(p: Pen, s: Scene): String {
    val offered = availableShortcuts(s.snapshot)
    val actions = s.config.actions.filter { it in offered }.ifEmpty { offered.take(1) }
    val split = s.config.split && actions.size > 1
    p.card = !split
    val gap = if (split) 8f else 0f
    val edge = if (split || actions.size == 1) 0f else if (p.h < 100) 4f else 8f
    val rows = gridOf(actions.size, p.w, p.h)
    val rh = (p.h - 2 * edge - gap * (rows.size - 1)) / rows.size
    // One size for all words, the largest at which the longest still fits.
    val tight = (p.w - 2 * edge - gap * (rows.max() - 1)) / rows.max()
    val art = s.config.view == "art" && min(tight, rh) >= 54
    val word = actions.minOf { p.shrink(s.actionName(it), tight - (if (art) 2 * artPad(tight) else 4f), if (art) (if (tight < 130) 13f else 16f) else 11.5f, 8.5f, if (art) SEMI else MEDIUM) }
    var i = 0
    rows.forEachIndexed { r, n ->
        val cw = (p.w - 2 * edge - gap * (n - 1)) / n
        for (c in 0 until n) {
            val x = edge + c * (cw + gap); val y = edge + r * (rh + gap)
            if (split) p.box(Tok.CARD, x, y, cw, rh, 22f)
            cell(p, s, actions[i++], x, y, cw, rh, word)
        }
    }
    i = 0
    if (actions.size > 1) p.taps = rows.map { n -> List(n) { actions[i++].path } }
    return actions.first().path
}

private fun artPad(w: Float) = if (w < 76) 7f else if (w < ONE_WIDE) 11f else 15f

private fun cell(p: Pen, s: Scene, a: Shortcut, x: Float, y: Float, w: Float, h: Float, word: Float) {
    val name = s.actionName(a)
    p.spoken += name
    val label = s.config.label
    if (s.config.view == "art" && min(w, h) >= 54) {
        p.clipped(x, y, w, h, 22f) { art(p, s, a, x, y, w, h, label) }
        if (label) {
            val pad = artPad(w)
            p.text(name, x + pad, y + h - max(pad, 10f) + 1, word, face = SEMI, width = w - 2 * pad + 2)
        }
        return
    }
    val round = s.config.view != "icon"
    val wide = w > h * 1.7f && label
    val room = if (wide) min(h - 16, 52f) else min(w - 10, h - (if (label) 26 else 10))
    val size = min(room, if (round) 60f else 40f).coerceAtLeast(14f)
    val words = label && (wide || h - size >= 20)
    val cx = if (wide) x + 14 + size / 2 else x + w / 2
    val cy = if (wide || !words) y + h / 2 else y + (h - size - 17) / 2 + size / 2
    if (round) p.dot(Tok.MUTED, cx, cy, size / 2)
    glyph(p, a, cx, cy, if (round) size * 0.46f else size * 0.78f, Tok.TEXT)
    if (!words) return
    if (wide) p.text(name, cx + size / 2 + 10, cy + 5, 14f, face = MEDIUM, width = x + w - 10 - (cx + size / 2 + 10))
    else p.text(name, cx, cy + size / 2 + 15, word, face = MEDIUM, width = w - 4, align = 0.5f)
}

/** A little picture of what the action opens, drawn from the student's own data where there is some. It fills the top and may run off the edge. */
private fun art(p: Pen, s: Scene, a: Shortcut, x: Float, y: Float, w: Float, h: Float, label: Boolean) {
    val pad = artPad(w)
    // The room above the word.
    val ax = x + pad; val ay = y + pad; val aw = w - 2 * pad
    val bh = (h - 2 * pad - (if (!label) 0f else if (w < ONE_WIDE) 20f else 26f)).coerceAtLeast(18f)
    when (a) {
        Shortcut.STUDENT_ID -> {
            // The card, leaning, its right side out of the picture.
            val cw = min(aw * 1.15f, bh * 1.7f); val ch = cw / 1.6f
            val cx = x + w - cw * 0.92f; val cy = ay + (bh - ch) / 2 + 1
            p.turned(-9f, cx + cw / 2, cy + ch / 2) {
                p.box(Tok.MUTED, cx, cy, cw, ch, ch * 0.16f)
                p.outline(Tok.DIM, cx, cy, cw, ch, ch * 0.16f, 1.2f, 0.7f)
                val ph = ch * 0.5f
                p.box(Tok.ACCENT, cx + ch * 0.16f, cy + ch * 0.18f, ph * 0.82f, ph, ph * 0.18f, 0.9f)
                p.eraseDot(cx + ch * 0.16f + ph * 0.41f, cy + ch * 0.18f + ph * 0.38f, ph * 0.17f, Tok.ACCENT)
                p.box(Tok.TEXT, cx + ch * 0.74f, cy + ch * 0.24f, cw * 0.36f, ch * 0.085f, ch * 0.05f)
                p.box(Tok.SUB, cx + ch * 0.74f, cy + ch * 0.42f, cw * 0.24f, ch * 0.07f, ch * 0.04f, 0.8f)
                p.box(Tok.DIM, cx + ch * 0.16f, cy + ch * 0.8f, cw * 0.55f, ch * 0.06f, ch * 0.03f, 0.8f)
            }
        }
        Shortcut.AUTHENTICATOR -> {
            // A code of six, none of it real, and its time running down.
            val r = min(bh / 2 - 1, aw * 0.36f); val cx = if (w > h * 1.4f) ax + r + 2 else x + w / 2; val cy = ay + bh / 2
            p.ring(Tok.LINE, cx, cy, r, 3f)
            p.arc(Tok.ACCENT, cx, cy, r, -90f, 250f, 3.4f)
            val d = r * 0.3f
            for (row in 0..1) for (c in -1..1) p.dot(Tok.TEXT, cx + c * d * 1.25f, cy + (row - 0.5f) * d * 1.5f, d * 0.36f)
        }
        Shortcut.REPORT_ABSENCE -> {
            // The week, one day crossed out.
            val cols = 5; val rows = if (bh > aw * 0.42f) 3 else 2
            val gap = min(aw / cols, bh / rows); val r = gap * 0.3f
            val gx = ax + r; val gy = ay + (bh - gap * rows) / 2 + gap / 2
            for (i in 0 until cols * rows) {
                val cx = gx + (i % cols) * gap; val cy = gy + (i / cols) * gap
                if (i == cols + 2) { val q = r * 0.95f; p.line(Tok.BAD, cx - q, cy - q, cx + q, cy + q, r * 0.62f); p.line(Tok.BAD, cx - q, cy + q, cx + q, cy - q, r * 0.62f) }
                else p.dot(if (i < cols + 2) Tok.DIM else Tok.LINE, cx, cy, r)
            }
        }
        Shortcut.TIMETABLE -> {
            // The student's own week.
            val v = resolveWeek(s.snapshot.agenda, s.now, s.zone)
            val n = 5; val gap = if (aw < 80) 3f else 4f
            val cw = min((aw - gap * (n - 1)) / n, 26f); val hour = bh / (v.to - v.from)
            for (i in 0 until n) for (b in v.blocks.getOrElse(i) { emptyList() }) {
                val e = b.entry
                fun at(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(s.zone).let { it.hour + it.minute / 60f - v.from } * hour
                val today = v.days[i] == s.today
                val bh2 = (at(e.endOrDefault) - at(e.start) - 1.5f).coerceAtLeast(2.5f)
                p.box(if (e.isTest) Tok.BAD else if (today) Tok.ACCENT else Tok.DIM, ax + i * (cw + gap), ay + at(e.start), cw, bh2, min(3f, bh2 / 2), if (today || e.isTest) 1f else 0.6f)
            }
        }
        Shortcut.GRADES -> {
            val all = s.snapshot.subjects.filter { it.dots.isNotEmpty() }
            val rows = min(all.size, (bh / 13).toInt().coerceIn(1, 4))
            if (rows == 0) glyph(p, a, ax + bh / 2, ay + bh / 2, bh * 0.8f, Tok.TEXT)
            else {
                val start = scaleStart(all.take(rows).flatMap { it.dots.map { d -> d.score } })
                val step = bh / rows
                all.take(rows).forEachIndexed { i, sub -> gradeLine(p, sub, ay + step * (i + 0.5f), ax + 3, x + w - pad - 3, start, 0.68f, false) }
            }
        }
        Shortcut.ABSENCES -> {
            // Days as bars, one of them short.
            val n = 7; val gap = aw / n; val bw = min(gap * 0.5f, 9f)
            val full = floatArrayOf(1f, 1f, 0.35f, 1f, 0.7f, 1f, 1f)
            for (i in 0 until n) {
                val bx = ax + i * gap + (gap - bw) / 2; val part = full[i] * bh
                p.box(Tok.LINE, bx, ay, bw, bh, bw / 2)
                p.box(if (full[i] < 0.5f) Tok.WARN else Tok.DIM, bx, ay + bh - part, bw, part, bw / 2)
            }
        }
        Shortcut.DOCUMENTS -> {
            val ph = min(bh * 1.05f, aw * 1.05f); val pw = ph * 0.74f; val px = if (w > h * 1.4f) ax + pw * 0.4f else x + (w - pw) / 2
            val ay = ay + max(0f, (bh - ph) / 2)
            p.turned(9f, px + pw / 2, ay + ph) { p.box(Tok.LINE, px, ay + 2, pw, ph, 5f) }
            p.turned(-4f, px + pw / 2, ay + ph) {
                p.box(Tok.MUTED, px, ay + 2, pw, ph, 5f)
                p.outline(Tok.DIM, px, ay + 2, pw, ph, 5f, 1.2f, 0.8f)
                p.box(Tok.ACCENT, px + pw * 0.16f, ay + 2 + ph * 0.16f, pw * 0.42f, ph * 0.075f, 2f)
                for (i in 0..2) p.box(Tok.DIM, px + pw * 0.16f, ay + 2 + ph * (0.36f + i * 0.15f), pw * (if (i == 2) 0.44f else 0.68f), ph * 0.055f, 2f)
            }
        }
        Shortcut.HOME -> {
            val size = min(bh * 1.05f, aw)
            p.stamp(Tok.TEXT, logo(s.context), if (w > h * 1.4f) ax else x + (w - size) / 2, ay + (bh - size) / 2, size, size)
        }
    }
}

/** Plain line icons in the style of the app's Lucide ones, [size] large around [cx], [cy]. */
fun glyph(p: Pen, a: Shortcut, cx: Float, cy: Float, size: Float, tok: Tok) {
    val u = size / 24f
    val x = cx - size / 2; val y = cy - size / 2
    val sw = 1.9f * u
    fun l(x0: Float, y0: Float, x1: Float, y1: Float) = p.line(tok, x + x0 * u, y + y0 * u, x + x1 * u, y + y1 * u, sw)
    fun r(x0: Float, y0: Float, x1: Float, y1: Float, c: Float) = p.outline(tok, x + x0 * u, y + y0 * u, (x1 - x0) * u, (y1 - y0) * u, c * u, sw)
    when (a) {
        Shortcut.STUDENT_ID -> { r(2f, 4f, 22f, 20f, 2.6f); p.ring(tok, x + 8.5f * u, y + 10.5f * u, 2.2f * u, sw); p.arc(tok, x + 8.5f * u, y + 17f * u, 3.4f * u, 200f, 140f, sw); l(15f, 10f, 18.5f, 10f); l(15f, 14f, 18.5f, 14f) }
        Shortcut.AUTHENTICATOR -> {
            p.trace(tok, Path().apply { moveTo(x + 12 * u, y + 2.2f * u); cubicTo(x + 14.5f * u, y + 4.4f * u, x + 17 * u, y + 5 * u, x + 20 * u, y + 5 * u); lineTo(x + 20 * u, y + 13 * u); cubicTo(x + 20 * u, y + 18 * u, x + 16.5f * u, y + 20.5f * u, x + 12 * u, y + 22 * u); cubicTo(x + 7.5f * u, y + 20.5f * u, x + 4 * u, y + 18 * u, x + 4 * u, y + 13 * u); lineTo(x + 4 * u, y + 5 * u); cubicTo(x + 7 * u, y + 5 * u, x + 9.5f * u, y + 4.4f * u, x + 12 * u, y + 2.2f * u); close() }, sw)
            l(9f, 12f, 11.2f, 14.2f); l(11.2f, 14.2f, 15.2f, 9.8f)
        }
        Shortcut.REPORT_ABSENCE -> { r(3f, 4f, 21f, 22f, 2.6f); l(3f, 10f, 21f, 10f); l(8f, 2f, 8f, 6f); l(16f, 2f, 16f, 6f); l(10f, 14f, 14f, 18f); l(14f, 14f, 10f, 18f) }
        Shortcut.TIMETABLE -> { r(3f, 4f, 21f, 22f, 2.6f); l(3f, 10f, 21f, 10f); l(8f, 2f, 8f, 6f); l(16f, 2f, 16f, 6f) }
        Shortcut.GRADES -> { l(2.5f, 7f, 21.5f, 7f); l(2.5f, 17f, 21.5f, 17f); for ((dx, dy) in listOf(15f to 7f, 8.5f to 17f)) { p.eraseDot(x + dx * u, y + dy * u, 3.4f * u, tok); p.ring(tok, x + dx * u, y + dy * u, 2.7f * u, sw) } }
        Shortcut.ABSENCES -> { p.ring(tok, cx, cy, 10 * u, sw); l(12f, 6.5f, 12f, 12f); l(12f, 12f, 15.6f, 14f) }
        Shortcut.DOCUMENTS -> { p.trace(tok, Path().apply { moveTo(x + 14 * u, y + 2 * u); lineTo(x + 6 * u, y + 2 * u); quadTo(x + 4 * u, y + 2 * u, x + 4 * u, y + 4 * u); lineTo(x + 4 * u, y + 20 * u); quadTo(x + 4 * u, y + 22 * u, x + 6 * u, y + 22 * u); lineTo(x + 18 * u, y + 22 * u); quadTo(x + 20 * u, y + 22 * u, x + 20 * u, y + 20 * u); lineTo(x + 20 * u, y + 8 * u); close(); moveTo(x + 14 * u, y + 2 * u); lineTo(x + 14 * u, y + 8 * u); lineTo(x + 20 * u, y + 8 * u) }, sw); l(8f, 13f, 16f, 13f); l(8f, 17f, 14f, 17f) }
        Shortcut.HOME -> p.stamp(tok, logo(p.context), x - size * 0.08f, y - size * 0.08f, size * 1.16f, size * 1.16f)
    }
}
