package com.schuly.app.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import com.schuly.app.R
import java.time.LocalDate

class TodayWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = load(context)
        val now = System.currentTimeMillis()
        val view = resolveToday(snapshot.agenda, now, zone())
        provideContent {
            if (!snapshot.signedIn) OpenSchuly(context, snapshot) else Today(context, snapshot, view, now)
        }
    }
}

private fun tapDay(context: Context, v: TodayView) = link(context, "timetable?day=${if (v.kind == Kind.HOLIDAY) (v.afterDay ?: v.day) else v.day}")

@Composable
private fun Today(context: Context, s: Snapshot, v: TodayView, now: Long) {
    Frame(tapDay(context, v), padding = if (fit() == Fit.LARGE) 12 else 14) {
        when (fit()) {
            Fit.SMALL -> Focus(context, s, v, now, big = false)
            Fit.MEDIUM -> when (v.kind) {
                Kind.HOLIDAY -> HolidayMedium(context, s, v)
                Kind.EMPTY -> Focus(context, s, v, now, big = true)
                else -> Row(GlanceModifier.fillMaxSize()) {
                    Box(GlanceModifier.defaultWeight().fillMaxHeight()) { Focus(context, s, v, now, big = true) }
                    HSpace(14)
                    Box(GlanceModifier.defaultWeight().fillMaxHeight()) { Following(context, v) }
                }
            }
            Fit.LARGE -> when (v.kind) {
                Kind.HOLIDAY -> HolidayLarge(context, s, v, now)
                Kind.EMPTY -> T(context.getString(if (s.ranOut(now)) R.string.w_open_schuly else R.string.w_no_lessons), 16, Pal.sub.provider, FontWeight.Medium, modifier = GlanceModifier.padding(4.dp))
                else -> DayColumn(context, s, v, now)
            }
        }
    }
}

private fun holidayName(context: Context, v: TodayView) = v.holidayTitle?.ifBlank { null } ?: context.getString(R.string.w_holidays)

/** The lesson the widget is about, or why there is none. */
@Composable
private fun Focus(context: Context, s: Snapshot, v: TodayView, now: Long, big: Boolean) {
    val accent = accentOf(s)
    val today = LocalDate.now(zone())
    val room = LocalSize.current.width.value.let { if (big && v.kind != Kind.HOLIDAY && v.kind != Kind.EMPTY) (it - 42) / 2 else it - 28 }
    Column(GlanceModifier.fillMaxSize()) {
        when (v.kind) {
            Kind.HOLIDAY -> {
                val name = fitTitle(context, holidayName(context, v), room, 22, 14)
                T(name.text, name.sp, Pal.text.provider, FontWeight.Bold, name.lines)
                VSpace(3)
                v.holidayUntil?.let { T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(it)), 13, Pal.sub.provider) }
            }
            Kind.EMPTY -> T(context.getString(if (s.ranOut(now)) R.string.w_open_schuly else R.string.w_no_lessons), 16, Pal.text.provider, FontWeight.Bold, 2)
            else -> {
                val e = v.focus!!
                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                    if (v.kind == Kind.RUNNING) {
                        Dot(accent, 7)
                        HSpace(5)
                        T(context.getString(R.string.w_now), 12, accent, FontWeight.Medium)
                    } else {
                        T(if (v.isToday) context.getString(R.string.w_next) else dayName(context, v.day, today), 12, Pal.sub.provider, FontWeight.Medium)
                    }
                    if (e.isTest) {
                        HSpace(8)
                        T(context.getString(R.string.w_test), 12, Pal.test.provider, FontWeight.Medium)
                    }
                }
                VSpace(3)
                val title = fitTitle(context, e.title, room, if (big) 19 else 17, 13)
                T(title.text, title.sp, Pal.text.provider, FontWeight.Bold, title.lines)
                val line = listOfNotNull(e.place, if (big) e.teacher else null).joinToString(", ")
                e.testName?.let { if (big) T(it, 12, Pal.test.provider, FontWeight.Medium) }
                if (line.isNotEmpty()) T(line, 12, Pal.sub.provider, lines = if (big) 2 else 1)
                Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
                if (v.kind == Kind.RUNNING) {
                    T(context.getString(R.string.w_until, Fmt.hm(e.endOrDefault)), 12, Pal.sub.provider, FontWeight.Medium)
                    VSpace(5)
                    Progress(v.progress(now), room, accent)
                } else {
                    Pic(Charts.number(context, Fmt.hm(e.start), if (big) 22f else 24f), accent)
                }
            }
        }
    }
}

/** What follows the focus on the same day, for the medium widget. */
@Composable
private fun Following(context: Context, v: TodayView) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
        val more = v.following.take(((LocalSize.current.height.value - 28 + 9) / 45).toInt().coerceIn(1, 3))
        if (more.isEmpty()) T(context.getString(R.string.w_done), 13, Pal.sub.provider, FontWeight.Medium)
        more.forEachIndexed { i, e ->
            if (i > 0) VSpace(9)
            Row(verticalAlignment = Alignment.Vertical.Top) {
                Box(GlanceModifier.width(40.dp)) { T(Fmt.hm(e.start), 12, if (e.isTest) Pal.test.provider else Pal.sub.provider, FontWeight.Medium) }
                Column {
                    T(e.title, 13, Pal.text.provider, FontWeight.Medium)
                    e.place?.let { T(it, 11, Pal.sub.provider) }
                }
            }
        }
    }
}

/** The holiday's name and end, and below it what comes after: the first school day, else the next entries. */
@Composable
private fun HolidayMedium(context: Context, s: Snapshot, v: TodayView) {
    val room = LocalSize.current.width.value - 28
    val name = fitTitle(context, holidayName(context, v), room, 22, 14)
    Column(GlanceModifier.fillMaxSize()) {
        T(name.text, name.sp, Pal.text.provider, FontWeight.Bold, name.lines)
        VSpace(2)
        v.holidayUntil?.let { T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(it)), 13, Pal.sub.provider) }
        Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
        val first = v.afterRows.firstOrNull { it.entry?.isSlot == true }?.entry
        if (first != null && v.afterDay != null) {
            T(context.getString(R.string.w_next_school_day), 11, Pal.sub.provider, FontWeight.Medium)
            T(Fmt.dayShortDate(v.afterDay) + "  " + Fmt.hm(first.start) + "  " + first.title, 13, Pal.text.provider, FontWeight.Medium)
        } else {
            val today = dayOf(System.currentTimeMillis(), zone())
            val next = s.upcoming.firstOrNull { dayOf(it.start, zone()) > today && !(it.type == "holiday" && it.title == v.holidayTitle) }
            if (next != null) {
                T(kindName(context, next.type), 11, kindColor(next.type), FontWeight.Medium)
                T(Fmt.dayShortDate(dayOf(next.start, zone())) + "  " + next.title, 13, Pal.text.provider, FontWeight.Medium)
            }
        }
    }
}

@Composable
private fun HolidayLarge(context: Context, s: Snapshot, v: TodayView, now: Long) {
    val room = LocalSize.current.width.value - 32
    val name = fitTitle(context, holidayName(context, v), room, 24, 16)
    val today = LocalDate.now(zone())
    Column(GlanceModifier.fillMaxSize().padding(horizontal = 4.dp)) {
        T(name.text, name.sp, Pal.text.provider, FontWeight.Bold, name.lines)
        VSpace(2)
        v.holidayUntil?.let { T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(it)), 13, Pal.sub.provider) }
        VSpace(12)
        if (v.afterDay != null && v.afterRows.isNotEmpty()) {
            T(context.getString(R.string.w_next_school_day), 11, Pal.sub.provider, FontWeight.Medium)
            VSpace(2)
            val after = TodayView(Kind.NEXT, v.afterDay, false, v.afterRows, null, null, emptyList(), null, null)
            DayColumn(context, s, after, now, header = false, extraTop = 70)
        } else {
            val list = s.upcoming.filter { dayOf(it.end ?: it.start, zone()) >= today && !(it.type == "holiday" && it.title == v.holidayTitle) }
            val cap = (((LocalSize.current.height.value - 24 - 90) / 56).toInt()).coerceIn(1, 5)
            list.take(cap).forEachIndexed { i, c ->
                if (i > 0) VSpace(10)
                ComingRow(context, c, today, narrow = LocalSize.current.width < 200.dp)
            }
        }
    }
}

private const val LESSON_ROW = 54
private const val NARROW_ROW = 62
private const val NARROW_SHORT_ROW = 50
private const val BREAK_ROW = 24
private const val NARROW_BREAK_ROW = 18

/** The day as the app's timeline draws it: time, rail with its markers, and a row per lesson, break and event. Over rows are dimmed and use the free room. */
@Composable
private fun DayColumn(context: Context, s: Snapshot, v: TodayView, now: Long, header: Boolean = true, extraTop: Int = 0) {
    val accent = accentOf(s)
    val today = LocalDate.now(zone())
    val narrow = LocalSize.current.width < 200.dp
    // What the time or the rail and the paddings leave for a title on a narrow widget.
    val titleRoom = LocalSize.current.width.value - 28 - 12 - 16 - 6
    fun titleOf(e: Entry): Fitted = if (narrow) fitTitle(context, e.title, titleRoom, 13, 11, bold = false) else Fitted(e.title, 14, 1)
    fun twoLines(e: Entry) = titleOf(e).let { t -> t.lines == 2 && ('\n' in t.text || t.text.length * t.sp * 0.54f > titleRoom) }
    val breakH = if (narrow) NARROW_BREAK_ROW else BREAK_ROW
    val all = v.rows
    fun h(r: Row) = if (r.isBreak) breakH else if (!narrow) LESSON_ROW else if (r.entry?.let(::twoLines) == true) NARROW_ROW else NARROW_SHORT_ROW
    val headerH = if (header) 38 else 0
    val cap = LocalSize.current.height.value - 24 - headerH - extraTop
    val focus = if (v.isToday) all.indexOfFirst { it.end > now }.coerceAtLeast(0) else 0
    // From the focus on as many rows as fit; what room is left goes to the rows before it.
    var to = focus
    var total = 0f
    while (to < all.size && total + h(all[to]) <= cap) { total += h(all[to]); to++ }
    // A break at the end leads nowhere.
    while (to > focus + 1 && all[to - 1].isBreak) { to--; total -= h(all[to]) }
    var from = focus
    while (from > 0 && total + h(all[from - 1]) <= cap) { from--; total += h(all[from]) }
    // A break at the top without its lesson says nothing.
    while (from < focus && all[from].isBreak) from++
    val shown = all.subList(from, to.coerceAtLeast(from + 1).coerceAtMost(all.size))
    Column(GlanceModifier.fillMaxSize()) {
        if (header) {
            Row(GlanceModifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.Vertical.Bottom) {
                T(dayName(context, v.day, today), 20, Pal.text.provider, FontWeight.Bold)
                if (!narrow) {
                    HSpace(8)
                    T(if (v.isToday) Fmt.dayShortDate(v.day) else Fmt.dayMonth(v.day), 13, Pal.sub.provider)
                }
            }
            VSpace(8)
        }
        shown.forEachIndexed { k, r ->
            val index = from + k
            val e = r.entry
            val over = v.isToday && r.end <= now
            val first = index == 0
            val last = index == all.size - 1
            if (e == null) {
                val lunch = r.isLunch(zone())
                val text = if (lunch && narrow) context.getString(R.string.w_lunch_name) else context.getString(if (lunch) R.string.w_lunch else R.string.w_break, r.minutes)
                Row(GlanceModifier.fillMaxWidth().height(breakH.dp).padding(horizontal = 6.dp), verticalAlignment = Alignment.Vertical.CenterVertically) {
                    if (!narrow) Box(GlanceModifier.width(40.dp)) { T(Fmt.hm(r.start), 11, if (over) Pal.dim.provider else Pal.sub.provider) }
                    Pic(Charts.rail(context, breakH.toFloat(), Charts.Marker.DIAMOND, breakH / 2f, first, last, over, 0f), accent)
                    HSpace(6)
                    T(text, 11, if (over) Pal.dim.provider else Pal.sub.provider)
                }
            } else {
                val rowH = h(r)
                val running = v.isToday && e.isSlot && now >= e.start && now < e.endOrDefault
                val progress = if (running) ((now - e.start).toFloat() / (e.endOrDefault - e.start)).coerceIn(0f, 1f) else 0f
                val marker = if (running) Charts.Marker.RUNNING else Charts.Marker.RING
                val base = GlanceModifier.fillMaxWidth().height(rowH.dp).padding(horizontal = 6.dp)
                val surface = if (running) base.background(Pal.muted.provider).cornerRadius(14.dp) else base
                val titleColor = if (over) Pal.dim.provider else Pal.text.provider
                val subColor = if (over) Pal.dim.provider else Pal.sub.provider
                Row(surface, verticalAlignment = Alignment.Vertical.CenterVertically) {
                    if (!narrow) Box(GlanceModifier.width(40.dp)) { T(Fmt.hm(e.start), 12, if (running) accent else if (e.isTest && !over) Pal.test.provider else subColor, FontWeight.Medium) }
                    Pic(Charts.rail(context, rowH.toFloat(), marker, if (narrow) 9f else 17f, first, last, over, progress), accent)
                    HSpace(6)
                    Column(GlanceModifier.defaultWeight()) {
                        if (narrow) {
                            Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                T(Fmt.hm(e.start), 11, if (running) accent else if (e.isTest && !over) Pal.test.provider else subColor, FontWeight.Medium)
                                if (e.isTest) {
                                    HSpace(6)
                                    T(context.getString(R.string.w_test), 11, if (over) Pal.dim.provider else Pal.test.provider, FontWeight.Medium)
                                }
                            }
                        }
                        Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                            if (e.isEvent) {
                                Dot(if (over) Pal.dim.provider else Pal.event.provider, 6); HSpace(5)
                            }
                            val title = titleOf(e)
                            T(title.text, title.sp, titleColor, FontWeight.Medium, title.lines)
                            if (e.isTest && !narrow) {
                                HSpace(6)
                                T(context.getString(R.string.w_test), 11, if (over) Pal.dim.provider else Pal.test.provider, FontWeight.Medium)
                            }
                        }
                        e.testName?.let { if (!narrow) T(it, 11, if (over) Pal.dim.provider else Pal.test.provider) }
                        val line = listOfNotNull(e.place, if (e.isSlot && !narrow) e.teacher else null).joinToString(", ")
                        if (line.isNotEmpty()) T(line, 11, subColor)
                    }
                    if (running && !narrow) {
                        HSpace(6)
                        T(context.getString(R.string.w_now), 11, accent, FontWeight.Medium)
                    }
                }
            }
        }
    }
}

/** A thin round progress line: the track, and the accent over the part that is done. */
@Composable
private fun Progress(done: Float, widthDp: Float, accent: androidx.glance.unit.ColorProvider) {
    Box(GlanceModifier.fillMaxWidth().height(4.dp).background(Pal.track.provider).cornerRadius(2.dp)) {
        if (done > 0f) Box(GlanceModifier.width((widthDp * done).coerceAtLeast(4f).dp).height(4.dp).background(accent).cornerRadius(2.dp)) {}
    }
}
