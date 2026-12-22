package com.schuly.app.widgets

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.sqrt

/** Everything a widget works out from the snapshot and the clock; no Android here, so it is tested on the JVM. */

private const val MINUTE = 60_000L
private const val MIN_BREAK = 5
private const val MAX_BREAK = 120

/** A line of the day: a lesson, test or event, or the break between two slots. */
data class Row(val entry: Entry?, val start: Long, val end: Long) {
    val isBreak get() = entry == null
    val minutes get() = ((end - start) / MINUTE).toInt()

    /** A break of half an hour or more between 11:00 and 13:30 is the lunch break, as in the app. */
    fun isLunch(zone: ZoneId): Boolean {
        if (entry != null || minutes < 30) return false
        val from = Instant.ofEpochMilli(start).atZone(zone)
        val to = Instant.ofEpochMilli(end).atZone(zone)
        return from.hour * 60 + from.minute >= 11 * 60 && to.hour * 60 + to.minute <= 13 * 60 + 30
    }
}

enum class Kind { RUNNING, NEXT, HOLIDAY, EMPTY }

/**
 * What the Today widget shows. [day] is today while a lesson is running or still to come and the next school day after the last
 * one; [rows] is that whole day with its breaks. In holidays [holidayUntil] is the last day of the holiday.
 */
data class TodayView(
    val kind: Kind,
    val day: LocalDate,
    val isToday: Boolean,
    val rows: List<Row>,
    val current: Entry?,
    val next: Entry?,
    val following: List<Entry>,
    val holidayUntil: LocalDate?,
    val holidayTitle: String?,
    /** In holidays: the first school day after them that the snapshot knows, and its rows. */
    val afterDay: LocalDate? = null,
    val afterRows: List<Row> = emptyList(),
) {
    /** The lesson the small widget is about. */
    val focus get() = current ?: next

    /** How far the running lesson is, 0 to 1. */
    fun progress(now: Long): Float {
        val c = current ?: return 0f
        return ((now - c.start).toFloat() / (c.endOrDefault - c.start)).coerceIn(0f, 1f)
    }
}

fun dayOf(ms: Long, zone: ZoneId): LocalDate = Instant.ofEpochMilli(ms).atZone(zone).toLocalDate()

fun startOfDay(day: LocalDate, zone: ZoneId): Long = day.atStartOfDay(zone).toInstant().toEpochMilli()

/** The rows of [day]: its slots, events and the breaks of 5 to 120 minutes between consecutive slots. */
fun dayRows(entries: List<Entry>, day: LocalDate, zone: ZoneId): List<Row> {
    val items = entries.filter { !it.isHoliday && dayOf(it.start, zone) == day }.sortedBy { it.start }
    val rows = mutableListOf<Row>()
    var previousEnd: Long? = null
    for (e in items) {
        val gap = previousEnd?.let { (e.start - it) / MINUTE }
        if (e.isSlot && previousEnd != null && gap != null && gap in MIN_BREAK..MAX_BREAK) rows += Row(null, previousEnd, e.start)
        rows += Row(e, e.start, e.endOrDefault)
        if (e.isSlot) previousEnd = e.endOrDefault
    }
    return rows
}

fun resolveToday(entries: List<Entry>, now: Long, zone: ZoneId): TodayView {
    val today = dayOf(now, zone)
    val slotsOf = { day: LocalDate -> entries.filter { it.isSlot && dayOf(it.start, zone) == day }.sortedBy { it.start } }

    fun view(day: LocalDate, running: Boolean): TodayView {
        val slots = slotsOf(day)
        val current = if (running) slots.firstOrNull { now >= it.start && now < it.endOrDefault } else null
        val next = current ?: slots.firstOrNull { it.start > now || !running }
        val after = slots.dropWhile { it !== next }.drop(1)
        return TodayView(if (current != null) Kind.RUNNING else Kind.NEXT, day, running, dayRows(entries, day, zone), current, next, after, null, null)
    }

    val todayHasMore = slotsOf(today).any { it.endOrDefault > now }
    if (todayHasMore) return view(today, true)

    fun holidayView(h: Entry, day: LocalDate, after: LocalDate?) = TodayView(Kind.HOLIDAY, day, true, emptyList(), null, null, emptyList(), dayOf((h.end ?: h.start) - 1, zone), h.title, after, after?.let { dayRows(entries, it, zone) } ?: emptyList())

    val holiday = entries.firstOrNull { it.isHoliday && now >= it.start && now < (it.end ?: it.start) }
    val upcomingDay = entries.filter { it.isSlot && dayOf(it.start, zone) > today }.minOfOrNull { dayOf(it.start, zone) }
    if (holiday != null && slotsOf(today).isEmpty()) {
        return holidayView(holiday, today, upcomingDay)
    }
    if (upcomingDay != null) return view(upcomingDay, false)
    if (holiday != null) return holidayView(holiday, today, null)
    return TodayView(Kind.EMPTY, today, true, emptyList(), null, null, emptyList(), null, null)
}

/**
 * The next moment the widgets' content changes: a start or end of a slot, midnight, and while a lesson runs every ten minutes
 * so its progress keeps up. Null when nothing is ahead within two days.
 */
fun nextBoundary(entries: List<Entry>, now: Long, zone: ZoneId): Long {
    val midnight = startOfDay(dayOf(now, zone).plusDays(1), zone)
    val limit = now + 36 * 60 * MINUTE
    var best = min(midnight, limit)
    var running = false
    for (e in entries) {
        if (e.isHoliday) continue
        for (t in longArrayOf(e.start, e.endOrDefault)) if (t > now && t < best) best = t
        if (e.isSlot && now >= e.start && now < e.endOrDefault) running = true
    }
    return if (running) min(best, now + 10 * MINUTE) else best
}

/** A grade's tone: below 4 fails, below 4.5 is close, 5 and up is good. */
enum class Tone { BAD, WARN, OK, GOOD }

fun tone(grade: Double): Tone = when {
    grade < 4 -> Tone.BAD
    grade < 4.5 -> Tone.WARN
    grade >= 5 -> Tone.GOOD
    else -> Tone.OK
}

/** "5.0", "4.5", "3.75": one decimal for whole and half grades, two otherwise. */
fun gradeLabel(g: Double): String = if ((g * 2) % 1.0 == 0.0) String.format(java.util.Locale.ROOT, "%.1f", g) else String.format(java.util.Locale.ROOT, "%.2f", g)

/** How the printed Zeugnis shows an average: 4.25 is 4.3. */
fun oneDecimal(v: Double): String = String.format(java.util.Locale.ROOT, "%.1f", Math.round(v * 10 + 1e-9) / 10.0)

/** The shared grade line starts at 3, or lower when a grade needs it; it ends at 6. */
fun scaleStart(grades: Iterable<Double>): Int = grades.fold(3) { low, g -> min(low, floor(g).toInt()) }.coerceIn(1, 3)

fun scaleAt(grade: Double, start: Int): Float = ((grade - start) / (6 - start)).toFloat().coerceIn(0f, 1f)

/** A dot's radius from its weight, as in the app: by area. */
fun dotRadius(weight: Double): Float = (5.5 * sqrt(weight.coerceIn(0.4, 2.5))).coerceIn(3.8, 8.0).toFloat()

/** Days from [from] to [to], for "in 3 days". */
fun daysBetween(from: LocalDate, to: LocalDate): Int = java.time.temporal.ChronoUnit.DAYS.between(from, to).toInt()
