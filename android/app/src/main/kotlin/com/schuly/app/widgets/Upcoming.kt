package com.schuly.app.widgets

import com.schuly.app.R
import kotlin.math.min

private fun kindTok(type: String) = when (type) { "test" -> Tok.BAD; "event" -> Tok.EVENT; else -> Tok.WARN }
private fun Scene.kindName(type: String) = s(when (type) { "test" -> R.string.w_test; "event" -> R.string.w_event; else -> R.string.w_holiday })

/** The next test, event or holiday counted down, or the list of them. */
fun paintUpcoming(p: Pen, s: Scene): String {
    val list = comingUp(s.snapshot, s.now, s.zone, s.config.tests, s.config.events, s.config.holidays)
    if (list.isEmpty()) {
        p.nothing(s.s(if (s.snapshot.ranOut(s.now)) R.string.w_open_schuly else R.string.w_nothing_coming))
        return "timetable"
    }
    fun link(c: Coming) = "timetable?day=${dayOf(c.start, s.zone)}"
    val view = s.config.view.takeIf { it != "auto" } ?: if (p.w >= ONE_WIDE && p.h >= ONE_HIGH) "list" else "next"
    if (view == "next" || p.room == Room.TINY) next(p, s, list.first()) else list(p, s, list, ::link)
    return link(list.first())
}

private fun next(p: Pen, s: Scene, c: Coming) {
    val pad = p.pad
    val day = dayOf(c.start, s.zone)
    val days = daysBetween(s.today, day)
    val tok = kindTok(c.type)
    val on = c.type == "holiday" && days <= 0 && c.end != null
    val name = c.title.ifBlank { s.kindName(c.type) }
    val width = p.w - 2 * pad
    val big = if (on || days <= 0) null else "$days"
    val word = if (on) s.s(R.string.w_until, s.dayMonth(dayOf(c.end!! - 1, s.zone))) else if (days <= 0) s.s(R.string.w_today) else s.context.resources.getQuantityString(R.plurals.w_days, days)
    val at = if (c.type == "holiday") s.dayDate(day) else s.dayDate(day) + ", " + s.hm(c.start)
    // Two narrow cells are as tall as they are wide: the number stands on the title there as well.
    val square = p.w < 200 && p.h >= 110 && p.h < ONE_HIGH
    if (p.room == Room.BAR && !square) {
        val slim = p.w < 230
        val gap = if (slim) 10f else 14f
        val size = min((p.h - 2 * pad) / 0.71f * 0.72f, if (slim) 34f else 46f)
        var x = pad
        if (big != null) {
            val col = maxOf(p.measure(big, size, SEMI), p.measure(word, 11.5f, MEDIUM))
            val top = (p.h - size * 0.71f - 16) / 2
            p.text(big, pad + col / 2, top + size * 0.71f, size, face = SEMI, align = 0.5f)
            p.text(word, pad + col / 2, top + size * 0.71f + 15, 11.5f, Tok.SUB, MEDIUM, align = 0.5f)
            x += col + gap
            p.line(Tok.LINE, x, p.h / 2 - 20, x, p.h / 2 + 20, 1f)
            x += gap
        }
        val title = p.fit(name, p.w - pad - x, p.h - 2 * pad - 8, 15f, 9.5f)
        val top = (p.h - title.height - 15) / 2
        p.lines(title, x, top)
        p.text(if (big == null && !on && c.type != "holiday") word + ", " + s.hm(c.start) else if (big == null) word else if (p.measure(at, 12f, MEDIUM) > p.w - pad - x) s.dayDate(day) else at, x, top + title.height + 11, 12f, tok, MEDIUM, p.w - pad - x)
        return
    }
    if (p.w < ONE_WIDE || square) {
        // The number leads, the title says what for.
        if (big == null) {
            p.text(word, pad, pad + 10, p.shrink(word, width - 1, 13f, 9f, SEMI), tok, SEMI, width)
            val time = if (c.type == "holiday" || p.h < 96) null else s.hm(c.start)
            p.lines(p.fit(name, width, p.h - 2 * pad - 18 - (if (time == null) 0 else 14), 15f, 7.5f, 4), pad, pad + 16)
            time?.let { p.text(it, pad, p.h - pad, 12f, Tok.SUB, MEDIUM) }
            return
        }
        val size = min(min(p.h * 0.46f, 52f), width / p.measure(big, 100f, SEMI) * 100f)
        val wide = p.text(big, pad - 1, pad + size * 0.71f, size, face = SEMI)
        if (wide + 6 + p.measure(word, 11.5f, MEDIUM) <= width) p.text(word, pad + wide + 4, pad + size * 0.71f, 11.5f, Tok.SUB, MEDIUM)
        val top = pad + size * 0.71f + 8
        val title = p.fit(name, width, p.h - pad - top + 2, if (square) 15f else 12.5f, 7.5f, if (p.h >= ONE_HIGH) 4 else if (p.h >= 110) 3 else 2, MEDIUM)
        p.lines(title, pad, p.h - pad - title.height + 2, tok, MEDIUM)
        return
    }
    p.text(s.kindName(c.type), pad, pad + 9.5f, 12f, tok, MEDIUM)
    val title = p.fit(name, width, p.h - 2 * pad - 80, 20f, 12f, 3)
    p.lines(title, pad, pad + 18)
    if (pad + 18 + title.height + 14 < p.h - pad - 42) p.text(at, pad, pad + 18 + title.height + 12, 12f, Tok.SUB, width = width)
    if (big != null) {
        val size = min(56f, (p.h - 2 * pad) * 0.42f)
        val wide = p.text(big, pad - 2, p.h - pad, size, face = SEMI)
        p.text(word, pad + wide + 5, p.h - pad, 14f, Tok.SUB, MEDIUM)
    } else p.text(word, pad, p.h - pad, 22f, face = SEMI, width = width)
}

private fun list(p: Pen, s: Scene, list: List<Coming>, link: (Coming) -> String) {
    val pad = p.pad
    val narrow = p.w < 200
    if (p.w < ONE_WIDE) return slimList(p, s, list, link)
    val top0 = if (s.config.label && p.h >= 200) p.label(s.s(R.string.widget_upcoming_label)) + 2 else pad - 4
    val space = p.h - top0 - pad + 4
    val rows = (space / 46f).toInt().coerceIn(1, list.size)
    val rh = min(space / rows, 58f)
    val y0 = if (top0 > pad) top0 else (p.h - rows * rh) / 2
    val chip = min(rh - 6, 42f)
    list.take(rows).forEachIndexed { i, c ->
        val y = y0 + i * rh; val mid = y + rh / 2
        val day = dayOf(c.start, s.zone)
        val days = daysBetween(s.today, day)
        val tok = kindTok(c.type)
        val cw = if (narrow) 32f else 38f
        p.box(Tok.MUTED, pad, mid - chip / 2, cw, chip, 11f)
        p.text(s.weekdayShort(day).uppercase(), pad + cw / 2, mid - 5, 9f, Tok.SUB, MEDIUM, align = 0.5f)
        p.text("${day.dayOfMonth}", pad + cw / 2, mid + 11, 16f, face = SEMI, align = 0.5f)
        val left = pad + cw + 10
        val name = c.title.ifBlank { s.kindName(c.type) }
        val right = p.w - pad
        if (narrow) {
            p.text(name, left, mid - 1.5f, 12f, Tok.TEXT, MEDIUM, right - left)
            p.text(s.daysLeft(days), left, mid + 12.5f, 11f, tok, MEDIUM, right - left)
        } else {
            val dw = maxOf(p.text(s.kindName(c.type), right, mid - 1.5f, 11.5f, tok, MEDIUM, align = 1f), p.text(s.daysLeft(days), right, mid + 12.5f, 11.5f, Tok.SUB, align = 1f)) + 10
            p.text(name, left, mid - 1.5f, 13.5f, Tok.TEXT, MEDIUM, right - left - dw)
            val sub = if (c.type == "holiday") c.end?.let { s.s(R.string.w_until, s.dayMonth(dayOf(it - 1, s.zone))) } ?: "" else listOfNotNull(s.hm(c.start), c.place?.takeIf { s.config.room }).joinToString(", ")
            p.text(sub, left, mid + 12.5f, 11.5f, Tok.SUB, width = right - left - dw)
        }
    }
    if (rows > 1 && top0 < pad) p.taps = list.take(rows).map { listOf(link(it)) }
}

/** One cell wide: the day above its name, without the date tile. */
private fun slimList(p: Pen, s: Scene, list: List<Coming>, link: (Coming) -> String) {
    val pad = p.pad
    val space = p.h - 2 * pad + 4
    val rows = (space / 46f).toInt().coerceIn(1, list.size)
    val rh = min(space / rows, 60f)
    val y0 = pad - 2 + (space - rows * rh) / 2
    list.take(rows).forEachIndexed { i, c ->
        val y = y0 + i * rh
        val day = dayOf(c.start, s.zone)
        p.text(if (day == s.today) s.s(R.string.w_today) else s.weekdayShort(day) + " " + day.dayOfMonth, pad, y + 9, 11f, kindTok(c.type), SEMI, p.w - 2 * pad)
        p.lines(p.fit(c.title.ifBlank { s.kindName(c.type) }, p.w - 2 * pad, rh - 16, 12f, 9.5f, 2, MEDIUM), pad, y + 13, Tok.TEXT, MEDIUM)
    }
    if (rows > 1) p.taps = list.take(rows).map { listOf(link(it)) }
}
