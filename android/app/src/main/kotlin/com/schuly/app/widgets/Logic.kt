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

/** Where a long compound may break: before these tails, never in the middle of a part. */
private val TAILS = listOf("ferien", "woche", "tag", "prüfung", "stunde", "unterricht", "test", "arbeit", "lektion", "bildung", "technik", "abend", "break", "holidays", "week", "exam", "lesson")

/** "Weihnachtsferien" as "Weihnachts-" and "ferien"; a word without a known tail stays whole. */
fun splitCompound(word: String): List<String> {
    val at = TAILS.map { word.lowercase().lastIndexOf(it) }.filter { it > 2 && word.length > 8 }.maxOrNull() ?: return listOf(word)
    return listOf(word.substring(0, at).trimEnd('-') + "-", word.substring(at))
}

/** A slot of the week and its share of the column when several overlap. */
data class Block(val entry: Entry, val lane: Int, val lanes: Int)

data class WeekView(val days: List<LocalDate>, val blocks: List<List<Block>>, val from: Int, val to: Int)

/** The week with the next lesson in it: this one until its last lesson is over. Monday to Friday, and the weekend only with lessons on it. */
fun resolveWeek(entries: List<Entry>, now: Long, zone: ZoneId): WeekView {
    val slots = entries.filter { it.isSlot }
    val day = slots.filter { it.endOrDefault > now }.minOfOrNull { dayOf(it.start, zone) } ?: dayOf(now, zone)
    val monday = day.minusDays((day.dayOfWeek.value - 1).toLong())
    fun of(d: LocalDate) = slots.filter { dayOf(it.start, zone) == d }.sortedBy { it.start }
    val days = (0L..6L).map { monday.plusDays(it) }.let { week -> week.take(week.indexOfLast { of(it).isNotEmpty() }.coerceAtLeast(4) + 1) }
    fun hour(ms: Long) = Instant.ofEpochMilli(ms).atZone(zone).let { it.hour + it.minute / 60.0 }
    val from = slots.minOfOrNull { floor(hour(it.start)).toInt() } ?: 8
    val to = slots.maxOfOrNull { kotlin.math.ceil(hour(it.endOrDefault)).toInt() } ?: 17
    return WeekView(days, days.map { lanes(of(it)) }, from, if (to > from) to else from + 1)
}

/** Slots that overlap share the column side by side. */
fun lanes(slots: List<Entry>): List<Block> {
    val out = ArrayList<Block>()
    val open = ArrayList<Pair<Entry, Int>>()
    val ends = ArrayList<Long>()
    fun close() { open.mapTo(out) { (e, lane) -> Block(e, lane, ends.size) }; open.clear(); ends.clear() }
    for (e in slots) {
        if (ends.isNotEmpty() && ends.all { it <= e.start }) close()
        val free = ends.indexOfFirst { it <= e.start }
        if (free < 0) { ends += e.endOrDefault; open += e to ends.size - 1 } else { ends[free] = e.endOrDefault; open += e to free }
    }
    close()
    return out
}

/** What is still to come, soonest first, of the kinds asked for: today's tests, then the app's own list, which starts tomorrow. */
fun comingUp(s: Snapshot, now: Long, zone: ZoneId, tests: Boolean, events: Boolean, holidays: Boolean): List<Coming> {
    val today = dayOf(now, zone)
    val soon = s.agenda.filter { it.isTest && it.start > now && dayOf(it.start, zone) == today }.map { Coming(it.type, it.testName ?: it.title, it.place, it.start, it.end) }
    return (soon + s.upcoming.filter { dayOf((it.end ?: it.start).let { e -> if (it.type == "holiday") e - 1 else e }, zone) >= today && (dayOf(it.start, zone) > today || it.type == "holiday") })
        .filter { when (it.type) { "test" -> tests; "event" -> events; else -> holidays } }
        .sortedBy { it.start }
}

/** The rows and columns [n] cells take in a widget of this size: the split that leaves each cell the most room. */
fun gridOf(n: Int, w: Float, h: Float): List<Int> {
    if (n <= 1) return listOf(n)
    val rows = (1..n).maxByOrNull { r -> val c = (n + r - 1) / r; min(w / c, h / r * 0.95f) - (c * r - n) * 2f } ?: 1
    val base = n / rows
    // Rows that are not full come first, so the wider cells are on top.
    return List(rows) { base + if (it >= rows - n % rows) 1 else 0 }
}
