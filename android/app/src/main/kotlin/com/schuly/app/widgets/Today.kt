package com.schuly.app.widgets

import android.graphics.Path
import com.schuly.app.R
import java.time.LocalDate
import kotlin.math.max
import kotlin.math.min

/** The lesson that runs or comes next, what follows it, the whole day, or the week. */
fun paintToday(p: Pen, s: Scene): String {
    val v = resolveToday(s.snapshot.agenda, s.now, s.zone)
    val day = if (v.kind == Kind.HOLIDAY) v.afterDay ?: v.day else v.day
    val link = "timetable?day=$day"
    val view = s.config.view.takeIf { it != "auto" } ?: when {
        p.room == Room.TINY || p.room == Room.TOWER && p.h < 200 -> "lesson"
        p.room == Room.BAR -> if (p.w >= 260) "next" else "lesson"
        p.h >= 200 -> "day"
        else -> if (p.w >= 230) "next" else "lesson"
    }
    if (view == "week" && s.snapshot.agenda.any { it.isSlot }) { week(p, s); return link }
    when (v.kind) {
        Kind.EMPTY -> p.nothing(s.s(if (s.snapshot.ranOut(s.now)) R.string.w_open_schuly else R.string.w_no_lessons))
        Kind.HOLIDAY -> holiday(p, s, v)
        else -> when (view) {
            "day" -> day(p, s, v.rows, v.day, v.isToday, p.pad, header = true)
            "next" -> lessonAndNext(p, s, v)
            else -> lesson(p, s, v, p.w)
        }
    }
    return link
}

/** "Now" with its dot, "Next", or the day. */
private fun Scene.whenText(v: TodayView) = when { v.kind == Kind.RUNNING -> s(R.string.w_now); v.isToday -> s(R.string.w_next); else -> dayName(v.day) }

/** The one lesson, in a widget or in its left part [w]. */
private fun lesson(p: Pen, s: Scene, v: TodayView, w: Float) {
    val e = v.focus!!
    val pad = p.pad
    val running = v.kind == Kind.RUNNING
    val time = if (running) s.s(R.string.w_until, s.hm(e.endOrDefault)) else s.hm(e.start)
    val place = e.place?.takeIf { s.config.room }
    val teacher = e.teacher?.takeIf { s.config.teacher }
    val tint = if (e.isTest) Tok.BAD else if (running) Tok.ACCENT else Tok.SUB
    val whole = w == p.w
    // How far the lesson is, along the bottom edge.
    if (running && whole) {
        p.box(Tok.LINE, 0f, p.h - 4, p.w, 4f, 0f, 0.8f)
        p.box(Tok.ACCENT, 0f, p.h - 4, p.w * v.progress(s.now), 4f, 0f)
    }
    if (p.room == Room.BAR && whole && p.w < 230) return shortLesson(p, s, v, w)
    if (p.room == Room.BAR && whole) {
        val big = s.hm(if (running) e.endOrDefault else e.start)
        val size = min(28f, p.w * 0.13f)
        val head = if (running) s.s(R.string.w_until_word) else s.whenText(v)
        val col = max(p.measure(big, size, SEMI), p.measure(head, 11.5f, MEDIUM))
        val mid = p.h / 2 - (if (running) 1 else 0)
        p.text(head, pad, mid - size * 0.36f - 2, 11.5f, tint, MEDIUM)
        p.text(big, pad, mid + size * 0.62f, size, face = SEMI)
        val x = pad + col + 13
        p.line(Tok.LINE, x, mid - 20, x, mid + 20, 1f)
        val left = x + 13
        val sub = listOfNotNull(e.testName?.takeIf { p.w >= 260 }, place, teacher?.takeIf { p.w >= 230 }).joinToString(", ")
        val title = p.fit(e.title, p.w - pad - left, p.h - 2 * pad + 8 - (if (sub.isEmpty()) 0 else 15), 16f, 11f)
        val top = mid - (title.height + (if (sub.isEmpty()) 0 else 15)) / 2
        p.lines(title, left, top)
        if (sub.isNotEmpty()) p.text(sub, left, top + title.height + 11, 12f, Tok.SUB, width = p.w - pad - left)
        return
    }
    val tiny = p.w < ONE_WIDE
    val x = pad; val width = w - pad - (if (whole) pad else 8f)
    var head = if (tiny) (if (running) time else if (v.isToday) time else s.weekdayShort(v.day) + " " + time) else s.whenText(v)
    if (tiny && p.measure(head, 11.5f, SEMI) > width) head = s.hm(if (running) e.endOrDefault else e.start)
    var hx = x
    if (running && !tiny) { p.dot(Tok.ACCENT, x + 3.5f, pad + 5.5f, 3.5f); hx += 12 }
    hx += p.text(head, hx, pad + 9.5f, if (tiny) 11.5f else 12f, tint, if (tiny) SEMI else MEDIUM, width)
    if (e.isTest && !tiny) p.text(s.s(R.string.w_test), hx + 8, pad + 9.5f, 12f, Tok.BAD, MEDIUM, x + width - hx - 8)
    val top = pad + (if (tiny) 15 else 19)
    val bottom = p.h - pad - (if (running && whole) 3 else 0)
    if (tiny) {
        val foot = if (place == null) 0f else 15f
        val title = p.fit(e.title, width, bottom - top - foot, 15f, 10.5f, if (p.h >= ONE_HIGH) 4 else 3)
        p.lines(title, x, top)
        if (place != null) p.text(place, x, bottom, 12f, Tok.SUB, MEDIUM, width)
        return
    }
    val big = 24f
    val title = p.fit(e.title, width, (bottom - top - big - 22).coerceAtLeast(20f), if (p.h >= 180) 22f else 19f, 12f, if (p.h >= 200) 3 else 2)
    p.lines(title, x, top)
    var y = top + title.height + 12
    e.testName?.let { if (y + 10 < bottom - big) { p.text(it, x, y, 12f, Tok.BAD, MEDIUM, width); y += 15 } }
    val sub = listOfNotNull(place, teacher).joinToString(", ")
    if (sub.isNotEmpty() && y < bottom - big * 0.8f) p.text(sub, x, y, 12.5f, Tok.SUB, width = width)
    if (running) {
        p.text(time, x, bottom - (if (whole) 0 else 11), if (whole) 15f else 12.5f, Tok.TEXT, SEMI, width)
        if (!whole) { p.box(Tok.LINE, x, bottom - 4, width, 4f, 2f); p.box(Tok.ACCENT, x, bottom - 4, max(4f, width * v.progress(s.now)), 4f, 2f) }
    } else p.text(time, x, bottom, big, face = SEMI)
}

/** The lesson, and beside or below it what follows on the same day. */
private fun lessonAndNext(p: Pen, s: Scene, v: TodayView) {
    if (p.w < ONE_WIDE && p.h < 180 || p.h < 84 && p.w < 230) return lesson(p, s, v, p.w)
    if (p.w >= 210) {
        val left = p.w * 0.5f
        if (p.room == Room.BAR) shortLesson(p, s, v, left) else lesson(p, s, v, left)
        follow(p, s, v, left + 6, p.pad - 2, p.h - 2 * p.pad + 4, true)
    } else {
        val rows = v.rows.dropWhile { it.entry !== v.focus }
        day(p, s, rows, v.day, v.isToday, p.pad, header = false)
    }
}

/** The lesson in the left half of a strip. */
private fun shortLesson(p: Pen, s: Scene, v: TodayView, w: Float) {
    val e = v.focus!!
    val running = v.kind == Kind.RUNNING
    val pad = p.pad
    val width = w - pad - (if (w == p.w) pad else 6f)
    val head = if (running) s.s(R.string.w_until, s.hm(e.endOrDefault)) else (if (v.isToday) "" else s.weekdayShort(v.day) + " ") + s.hm(e.start)
    val place = e.place?.takeIf { s.config.room }
    val foot = if (place == null) 0f else 15f
    val title = p.fit(e.title, width, p.h - 2 * pad - 15 - foot, if (w == p.w) 18f else 16f, 11f)
    val top = (p.h - 15 - title.height - foot) / 2
    p.text(head, pad, top + 9, 12f, if (e.isTest) Tok.BAD else if (running) Tok.ACCENT else Tok.SUB, MEDIUM, width)
    p.lines(title, pad, top + 15)
    if (place != null) p.text(place, pad, top + 15 + title.height + 10, 12f, Tok.SUB, width = width)
}

private fun follow(p: Pen, s: Scene, v: TodayView, x: Float, top: Float, h: Float, bar: Boolean) {
    val more = v.following
    val w = p.w - p.pad - x - 10
    p.line(Tok.LINE, x, p.pad, x, p.h - p.pad, 1f)
    val left = x + 12
    if (more.isEmpty()) { p.text(s.s(R.string.w_done), left, p.h / 2 + 4, 13f, Tok.SUB, MEDIUM, w); return }
    val rows = (h / 34f).toInt().coerceIn(1, min(more.size, 4))
    val rh = min(h / rows, 44f)
    val y0 = top + (h - rows * rh) / 2
    more.take(rows).forEachIndexed { i, e ->
        val mid = y0 + i * rh + rh / 2
        val place = e.place?.takeIf { s.config.room }
        p.text(s.hm(e.start), left, mid + (if (place == null) 4 else -2), 12f, if (e.isTest) Tok.BAD else Tok.SUB, MEDIUM)
        p.text(e.title, left + 40, mid + (if (place == null) 4 else -2), 13f, Tok.TEXT, MEDIUM, w - 42)
        if (place != null) p.text(place, left + 40, mid + 12, 11f, Tok.SUB, width = w - 42)
    }
}

/** The day as the app's timeline draws it: the time, the rail with its markers, and a row per lesson, break and event. */
private fun day(p: Pen, s: Scene, all: List<Row>, date: LocalDate, isToday: Boolean, startY: Float, header: Boolean) {
    val pad = p.pad
    // The narrowest cell has room for the words alone, without rail and breaks.
    val slim = p.w < 76
    val rows = all.filter { s.config.breaks && !slim || !it.isBreak }
    if (rows.isEmpty()) return p.nothing(s.s(R.string.w_no_lessons))
    val narrow = p.w < 200
    var top = startY
    if (header && s.config.label && p.h >= 170) {
        val size = if (p.w < ONE_WIDE) 15f else 19f
        val wide = p.text(s.dayName(date), pad, top + size * 0.74f, size, face = SEMI, width = p.w - 2 * pad)
        val at = if (isToday) s.dayDate(date) else s.dayMonth(date)
        if (p.w - 2 * pad - wide > p.measure(at, 12.5f) + 8) p.text(at, p.w - pad, top + size * 0.74f, 12.5f, Tok.SUB, align = 1f)
        top += size + 8
    }
    val space = p.h - top - pad + 4
    // A single cell has room for a time and a word per line, nothing more.
    val mini = p.w < ONE_WIDE && p.h < 200 || p.h < 110
    val lessonH = if (mini) 17f else if (narrow) 46f else 42f
    val breakH = if (mini) 0f else if (narrow) 18f else 22f
    val shownRows = if (mini) rows.filter { !it.isBreak } else rows
    fun h(r: Row) = if (r.isBreak) breakH else lessonH
    val focus = if (isToday) shownRows.indexOfFirst { it.end > s.now }.coerceAtLeast(0) else 0
    var to = focus; var total = 0f
    while (to < shownRows.size && total + h(shownRows[to]) <= space) { total += h(shownRows[to]); to++ }
    // A break at the end leads nowhere, and one at the top says nothing without its lesson.
    while (to > focus + 1 && shownRows[to - 1].isBreak) { to--; total -= h(shownRows[to]) }
    var from = focus
    if (s.config.past) while (from > 0 && total + h(shownRows[from - 1]) <= space) { from--; total += h(shownRows[from]) }
    while (from < focus && shownRows[from].isBreak) { total -= h(shownRows[from]); from++ }
    val shown = shownRows.subList(from, max(to, from + 1).coerceAtMost(shownRows.size))
    // What room is left goes to the lessons, up to a point.
    val lessons = shown.count { !it.isBreak }
    val extra = ((space - total) / lessons).coerceIn(0f, if (mini) 5f else 12f)
    var y = top
    if (!header || !s.config.label || p.h < 170) y += ((space - total - extra * lessons) / 2).coerceAtLeast(0f)

    val railX = if (mini) pad else if (narrow) pad + 6 else pad + 50
    val left = if (slim) pad else railX + (if (narrow) 13 else 16)
    val right = p.w - pad
    if (!mini && !slim) {
        // The rail runs from the first marker to the last, and on when the day goes on.
        val y1 = y + shown.sumOf { (h(it) + if (it.isBreak) 0f else extra).toDouble() }.toFloat()
        fun mark(r: Row) = if (r.isBreak) breakH / 2 else if (narrow) 10f else (lessonH + extra) / 2 - 7
        p.line(Tok.LINE, railX, if (from == 0) y + mark(shown.first()) else y, railX, if (shown.last() === shownRows.last()) y1 - h(shown.last()) - (if (shown.last().isBreak) 0f else extra) + mark(shown.last()) else y1, 1.5f, 1f, false)
    }
    for (r in shown) {
        val rh = h(r) + (if (r.isBreak) 0f else extra)
        val over = isToday && r.end <= s.now
        val strong = if (over) Tok.DIM else Tok.TEXT
        val soft = if (over) Tok.DIM else Tok.SUB
        val e = r.entry
        val mid = y + rh / 2
        if (e == null) {
            val lunch = r.isLunch(s.zone)
            val text = if (p.w < ONE_WIDE) s.s(R.string.w_minutes, r.minutes) else if (narrow && lunch) s.s(R.string.w_lunch_name) else s.s(if (lunch) R.string.w_lunch else R.string.w_break, r.minutes)
            p.eraseDot(railX, mid, 5f, Tok.LINE)
            p.shape(soft, Path().apply { moveTo(railX, mid - 3.4f); lineTo(railX + 3.4f, mid); lineTo(railX, mid + 3.4f); lineTo(railX - 3.4f, mid); close() })
            if (!narrow) p.text(s.hm(r.start), pad + 5, mid + 4, 11f, soft)
            p.text(text, left, mid + 4, 11f, soft, width = right - left)
        } else {
            val running = isToday && e.isSlot && s.now >= e.start && s.now < e.endOrDefault
            val tint = if (over) Tok.DIM else if (e.isTest) Tok.BAD else if (running) Tok.ACCENT else soft
            if (mini) {
                if (p.w < ONE_WIDE) {
                    // The names alone, the running one marked: a time as well would leave three letters of each.
                    p.box(if (tint == Tok.SUB) Tok.DIM else tint, pad - 1, mid - 5.5f, 3f, 11f, 1.5f)
                    p.text(e.title, pad + 7, mid + 4, 11.5f, strong, if (running) SEMI else MEDIUM, right - pad - 5)
                } else {
                    val wide = p.text(s.hm(e.start), pad, mid + 4, 11f, tint, MEDIUM)
                    p.text(e.title, pad + max(wide, 30f) + 6, mid + 4, 11.5f, strong, if (running) SEMI else MEDIUM, right - pad - 36)
                }
            } else {
                if (running) p.box(Tok.MUTED, pad - 6, y + 1, p.w - 2 * pad + 12, rh - 2, 13f)
                val my = y + (if (narrow) 10f else rh / 2 - 7)
                if (slim) Unit else if (running) {
                    val at = y + 8 + (rh - 16) * ((s.now - e.start).toFloat() / (e.endOrDefault - e.start)).coerceIn(0f, 1f)
                    p.line(Tok.ACCENT, railX, y + 2, railX, at, 2f, 1f, false)
                    p.dot(Tok.ACCENT, railX, at, 8f, 0.18f)
                    p.dot(Tok.ACCENT, railX, at, 4.6f)
                } else {
                    p.eraseDot(railX, my, 5.2f, Tok.LINE)
                    if (e.isEvent) p.dot(if (over) Tok.DIM else Tok.EVENT, railX, my, 3.6f) else p.ring(if (e.isTest) tint else soft, railX, my, 3.4f)
                }
                val sub = listOfNotNull(e.place?.takeIf { s.config.room || !e.isSlot }, e.teacher?.takeIf { s.config.teacher && !narrow }).joinToString(", ")
                if (narrow) {
                    val hx = p.text(s.hm(e.start), left, y + 14, 11f, tint, MEDIUM) + left + 6
                    val note = listOfNotNull(if (e.isTest) s.s(R.string.w_test) else null, sub.ifEmpty { null }).joinToString("  ")
                    if (note.isNotEmpty() && p.measure(note, 11f) <= right - hx) p.text(note, hx, y + 14, 11f, if (e.isTest && !over) Tok.BAD else soft, width = right - hx)
                    val title = p.fit(e.title, right - left, rh - 19, 12.5f, 10f, face = MEDIUM)
                    p.lines(title, left, y + 18, strong, MEDIUM)
                } else {
                    p.text(s.hm(e.start), pad + 5, my + 4.3f, 12f, tint, MEDIUM)
                    val tag = if (running) s.s(R.string.w_now) else if (e.isTest) s.s(R.string.w_test) else null
                    val tw = tag?.let { p.text(it, right - 4, my + 4.3f, 11.5f, tint, MEDIUM, align = 1f) + 14 } ?: 0f
                    val under = listOfNotNull(e.testName, sub.ifEmpty { null }).joinToString(", ")
                    p.text(e.title, left, (if (under.isEmpty()) mid else my) + 4.8f, 13.5f, strong, MEDIUM, right - left - tw)
                    if (under.isNotEmpty()) p.text(under, left, my + 19, 11.5f, soft, width = right - left - 4)
                }
            }
        }
        y += rh
    }
}

/** The week as the app's glance: a column per day, lessons plain, tests red, the running one in the accent. */
private fun week(p: Pen, s: Scene) {
    val v = resolveWeek(s.snapshot.agenda, s.now, s.zone)
    val pad = if (p.w < ONE_WIDE) 10f else 12f
    val names = p.h >= 84
    val hours = p.w >= 230 && p.h >= 170
    val x0 = pad + (if (hours) 20 else 0)
    val col = (p.w - pad - x0) / v.days.size
    val top = pad + (if (!names) 0 else if (p.h >= 170) 32 else 16)
    val hour = (p.h - pad - top) / (v.to - v.from)
    fun y(ms: Long): Float { val t = java.time.Instant.ofEpochMilli(ms).atZone(s.zone); return top + (t.hour + t.minute / 60f - v.from) * hour }
    if (hours) {
        val step = if (hour < 18) 2 else 1
        for (h in v.from until v.to) {
            p.line(Tok.LINE, x0, top + (h - v.from) * hour, p.w - pad, top + (h - v.from) * hour, 1f, 0.55f, false)
            if ((h - v.from) % step == 0) p.text("$h", x0 - 7, top + (h - v.from) * hour + 3.5f, 10f, Tok.SUB, align = 1f)
        }
    }
    val gap = if (col < 24) 1.5f else 2f
    v.days.forEachIndexed { i, d ->
        val x = x0 + i * col
        val today = d == s.today
        val mid = x + col / 2
        if (names) {
            val letter = if (col < 28) s.weekdayShort(d).take(1) else s.weekdayShort(d)
            if (p.h >= 170) {
                p.text(letter, mid, pad + 7, 10.5f, if (today) Tok.ACCENT else Tok.SUB, MEDIUM, align = 0.5f)
                p.text("${d.dayOfMonth}", mid, pad + 23, 14f, if (today) Tok.ACCENT else Tok.TEXT, SEMI, align = 0.5f)
            } else p.text(letter, mid, pad + 8, 10f, if (today) Tok.ACCENT else Tok.SUB, if (today) SEMI else MEDIUM, align = 0.5f)
        }
        for (b in v.blocks[i]) {
            val e = b.entry
            val wide = (col - 2 * gap) / b.lanes
            val bx = x + gap + b.lane * wide
            val by = y(e.start) + 0.75f
            val bh = max(y(e.endOrDefault) - y(e.start) - 1.5f, 3f)
            val over = e.endOrDefault <= s.now
            val running = !over && e.start <= s.now
            val r = min(6f, min(bh, wide) / 3)
            val tok = if (e.isTest) Tok.BAD else if (running) Tok.ACCENT else null
            val words = wide >= 34 && bh >= 13
            if (tok != null && !words) p.box(tok, bx, by, wide - (if (b.lanes > 1) 1 else 0), bh, r, if (over) 0.4f else 1f)
            else p.box(if (e.isTest) Tok.BAD_BG else Tok.MUTED, bx, by, wide - (if (b.lanes > 1) 1 else 0), bh, r, if (over) 0.7f else 1f)
            if (!words && tok == null) p.box(Tok.DIM, bx, by, wide, bh, r, if (over) 0.3f else 0.55f)
            if (words) {
                if (running) p.outline(Tok.ACCENT, bx + 0.6f, by + 0.6f, wide - 1.2f, bh - 1.2f, r, 1.2f)
                val ink = if (over) Tok.DIM else if (e.isTest) Tok.BAD else Tok.TEXT
                val lines = (bh - 4) / 11.5f
                val t = p.fit(e.title, wide - 7, bh - 4, 10.5f, 8.5f, lines.toInt().coerceIn(1, 3), MEDIUM)
                p.lines(t, bx + 3.5f, by + 2.5f, ink, MEDIUM)
                val used = 2.5f + t.height
                if (s.config.room && e.place != null && bh - used >= 12) p.text(e.place, bx + 3.5f, by + used + 9, 9f, if (over) Tok.DIM else Tok.SUB, width = wide - 7)
            }
        }
        if (today) {
            val t = java.time.Instant.ofEpochMilli(s.now).atZone(s.zone)
            if (t.hour in v.from until v.to && v.blocks[i].none { it.entry.start <= s.now && it.entry.endOrDefault > s.now }) { val ny = y(s.now); p.line(Tok.ACCENT, x + 1, ny, x + col - 1, ny, 1.4f); p.dot(Tok.ACCENT, x + 1.5f, ny, 2.8f) }
        }
    }
}

/** The holiday and its end, and below it what comes after: the first school day. */
private fun holiday(p: Pen, s: Scene, v: TodayView) {
    val pad = p.pad
    val name = v.holidayTitle?.ifBlank { null } ?: s.s(R.string.w_holidays)
    val until = v.holidayUntil?.let { s.s(R.string.w_until, s.dayMonth(it)) }
    val width = p.w - 2 * pad
    val first = v.afterRows.firstOrNull { it.entry?.isSlot == true }?.entry
    val large = p.h >= 230 && p.w >= ONE_WIDE && first != null
    val title = p.fit(name, width, (if (large) 60f else p.h - 2 * pad - 16), if (p.w < ONE_WIDE) 15f else 22f, 7.5f, if (p.room == Room.BAR) 1 else 3)
    if (p.room == Room.BAR) {
        val top = (p.h - title.height - 15) / 2
        p.lines(title, pad, top)
        until?.let { p.text(it, pad, top + title.height + 12, 12.5f, Tok.WARN, MEDIUM, width) }
        return
    }
    p.lines(title, pad, pad - 2)
    val y = pad + title.height + 10
    if (large) {
        until?.let { p.text(it, pad, y + 2, 13f, Tok.WARN, MEDIUM, width) }
        p.text(s.s(R.string.w_next_school_day) + ", " + s.dayDate(v.afterDay!!), pad, y + 32, 12f, Tok.SUB, MEDIUM, width)
        day(p, s, v.afterRows, v.afterDay, false, y + 42, header = false)
        return
    }
    if (p.h >= ONE_HIGH && first != null) {
        until?.let { p.text(it, pad, y + 2, 13f, Tok.WARN, MEDIUM, width) }
        p.text(s.dayDate(v.afterDay!!) + "  " + s.hm(first.start), pad, p.h - pad - 15, 11.5f, Tok.SUB, MEDIUM, width)
        p.text(first.title, pad, p.h - pad, 13f, Tok.TEXT, MEDIUM, width)
    } else until?.let { p.text(it, pad, p.h - pad, p.shrink(it, width - 1, 12.5f, 9f, MEDIUM), Tok.WARN, MEDIUM, width) }
}
