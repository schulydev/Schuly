package com.schuly.app.widgets

import android.content.Context
import com.schuly.app.R
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Everything a widget is drawn from. */
class Scene(val context: Context, val snapshot: Snapshot, val config: Config, val now: Long, val zone: ZoneId = ZoneId.systemDefault()) {
    val today: LocalDate = dayOf(now, zone)
    private val locale = Locale.getDefault()
    private val de get() = locale.language == "de"
    private fun f(pattern: String) = DateTimeFormatter.ofPattern(pattern, locale)

    fun s(id: Int, vararg args: Any): String = context.getString(id, *args)
    fun hm(ms: Long): String = f("HH:mm").format(java.time.Instant.ofEpochMilli(ms).atZone(zone))
    fun weekday(d: LocalDate): String = f("EEEE").format(d)
    fun weekdayShort(d: LocalDate): String = f("EEE").format(d).trimEnd('.')

    /** "6 Nov" in English, "6. Nov." in German. */
    fun dayMonth(d: LocalDate): String = if (de) f("d. MMM").format(d).trimEnd('.') + "." else f("d MMM").format(d)
    fun dayDate(d: LocalDate): String = weekdayShort(d) + ", " + dayMonth(d)

    /** "Today", "Tomorrow" or the weekday. */
    fun dayName(d: LocalDate): String = when (d) { today -> s(R.string.w_today); today.plusDays(1) -> s(R.string.w_tomorrow); else -> weekday(d) }
    fun daysLeft(days: Int): String = when { days <= 0 -> s(R.string.w_days_0); days == 1 -> s(R.string.w_days_1); else -> s(R.string.w_days_n, days) }
}

/** A cell is 60 to 110 dp wide and 80 to 145 tall, depending on the phone and its grid; two are at least 125 by 170. */
const val ONE_WIDE = 118f
const val ONE_HIGH = 150f

/** What the room allows: one cell, a flat strip, a narrow column, or a surface. */
enum class Room { TINY, BAR, TOWER, BLOCK }

val Pen.room get() = when {
    w < ONE_WIDE && h < ONE_HIGH -> Room.TINY
    h < ONE_HIGH -> Room.BAR
    w < ONE_WIDE -> Room.TOWER
    else -> Room.BLOCK
}

/** The space around the content, tighter on small widgets. */
val Pen.pad get() = if (w < 76) 9f else if (w < ONE_WIDE || h < 100) 12f else 16f

/** A word above the content, which every view shares. Returns where what follows starts. */
fun Pen.label(text: String, tok: Tok = Tok.SUB, x: Float = pad, width: Float = w - 2 * pad): Float {
    text(text, x, pad + 9.5f, 12f, tok, MEDIUM, width)
    return pad + 20f
}

/** What every widget is drawn by. Returns where a tap on it leads. */
fun paint(family: Family, p: Pen, s: Scene): String {
    if (!s.snapshot.signedIn) return openSchuly(p, s)
    return when (family) {
        Family.TODAY -> paintToday(p, s)
        Family.GRADES -> paintGrades(p, s)
        Family.UPCOMING -> paintUpcoming(p, s)
        Family.STUDENT_ID -> paintStudentId(p, s)
        Family.ACTIONS -> paintActions(p, s)
    }
}

/** The calm state of every widget when nobody is signed in. */
private fun openSchuly(p: Pen, s: Scene): String {
    val size = minOf(p.w - 2 * p.pad, (p.h - 2 * p.pad) * 0.5f, 44f)
    if (p.room == Room.BAR) {
        p.stamp(Tok.TEXT, logo(s.context), p.pad, (p.h - size) / 2, size, size)
        val t = p.fit(s.s(R.string.w_open_schuly), p.w - 2 * p.pad - size - 12, p.h - 2 * p.pad, 15f, 10f)
        p.lines(t, p.pad + size + 12, (p.h - t.height) / 2)
    } else {
        p.stamp(Tok.TEXT, logo(s.context), p.pad, p.pad, size, size)
        val t = p.fit(s.s(R.string.w_open_schuly), p.w - 2 * p.pad, p.h - 2 * p.pad - size - 6, 18f, 10f)
        p.lines(t, p.pad, p.h - p.pad - t.height)
    }
    return "home"
}

/** The saved days have run out, or there really is nothing: one line, as large as it fits. */
fun Pen.nothing(text: String) {
    val t = fit(text, w - 2 * pad, h - 2 * pad, 17f, 10f, 3)
    lines(t, pad, (h - t.height) / 2, Tok.SUB)
}

private var mark: android.graphics.Bitmap? = null

/** The Schuly mark, as the status bar has it: white on nothing, so it works as a mask. */
@Synchronized
fun logo(context: Context): android.graphics.Bitmap = mark ?: android.graphics.BitmapFactory.decodeResource(context.resources, R.drawable.ic_stat_schuly, android.graphics.BitmapFactory.Options().apply { inScaled = false; inTargetDensity = 640 }).extractAlpha().also { mark = it }
