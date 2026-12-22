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
import androidx.glance.appwidget.lazy.LazyColumn
import androidx.glance.appwidget.lazy.items
import androidx.glance.appwidget.provideContent
import androidx.glance.action.clickable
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

private fun tapDay(context: Context, v: TodayView) = link(context, "timetable?day=${v.day}")

@Composable
private fun Today(context: Context, s: Snapshot, v: TodayView, now: Long) {
    Frame(tapDay(context, v), padding = if (fit() == Fit.LARGE) 12 else 14) {
        when (fit()) {
            Fit.SMALL -> Focus(context, s, v, now, big = false)
            Fit.MEDIUM -> if (v.kind == Kind.HOLIDAY || v.kind == Kind.EMPTY) Focus(context, s, v, now, big = true) else Row(GlanceModifier.fillMaxSize()) {
                Box(GlanceModifier.defaultWeight().fillMaxHeight()) { Focus(context, s, v, now, big = true) }
                HSpace(14)
                Box(GlanceModifier.defaultWeight().fillMaxHeight()) { Following(context, v) }
            }
            Fit.LARGE -> DayList(context, s, v, now)
        }
    }
}

/** The lesson the widget is about, or why there is none. */
@Composable
private fun Focus(context: Context, s: Snapshot, v: TodayView, now: Long, big: Boolean) {
    val accent = accentOf(s)
    val today = LocalDate.now(zone())
    Column(GlanceModifier.fillMaxSize()) {
        when (v.kind) {
            Kind.HOLIDAY -> {
                val name = v.holidayTitle?.ifBlank { null } ?: context.getString(R.string.w_holidays)
                val room = LocalSize.current.width.value - 28
                T(name, fitSize(name, if (big) room else room, if (big) 22 else 18, 12), Pal.text.provider, FontWeight.Bold, 2)
                VSpace(2)
                v.holidayUntil?.let { T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(it)), 13, Pal.sub.provider) }
            }
            Kind.EMPTY -> T(context.getString(R.string.w_no_lessons), 18, Pal.text.provider, FontWeight.Bold, 2)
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
                // A long title gets a smaller size instead of breaking in the middle of a word.
                T(breakable(e.title), fitSize(e.title, LocalSize.current.width.value.let { if (big) (it - 42) / 2 else it - 28 }, if (big) 19 else 17, 13), Pal.text.provider, FontWeight.Bold, 2)
                val line = listOfNotNull(e.place, if (big) e.teacher else null).joinToString(", ")
                e.testName?.let { if (big) T(it, 12, Pal.test.provider, FontWeight.Medium) }
                if (line.isNotEmpty()) T(line, 12, Pal.sub.provider, lines = if (big) 2 else 1)
                Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
                if (v.kind == Kind.RUNNING) {
                    T(context.getString(R.string.w_until, Fmt.hm(e.endOrDefault)), 12, Pal.sub.provider, FontWeight.Medium)
                    VSpace(5)
                    Progress(v.progress(now), LocalSize.current.width.value.let { if (big) (it - 42) / 2 else it - 28 }, accent)
                } else {
                    Img(Charts.number(context, Fmt.hm(e.start), if (big) 30f else 26f, Ink.of(context, s).text))
                }
            }
        }
    }
}

/** What follows the focus on the same day, for the medium widget. */
@Composable
private fun Following(context: Context, v: TodayView) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
        val more = v.following.take(3)
        if (more.isEmpty() && v.kind != Kind.HOLIDAY && v.kind != Kind.EMPTY) T(context.getString(R.string.w_done), 13, Pal.sub.provider, FontWeight.Medium)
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

/** The whole day, as in the app's timeline: a time column, the entry, break gaps, the running lesson on a raised row. */
@Composable
private fun DayList(context: Context, s: Snapshot, v: TodayView, now: Long) {
    val accent = accentOf(s)
    val today = LocalDate.now(zone())
    val rows = if (v.isToday) v.rows.filter { it.end > now } else v.rows
    val tap = tapDay(context, v)
    val narrow = LocalSize.current.width < 200.dp
    Column(GlanceModifier.fillMaxSize()) {
        if (v.kind == Kind.RUNNING || v.kind == Kind.NEXT) {
            Row(GlanceModifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.Vertical.Bottom) {
                T(dayName(context, v.day, today), 20, Pal.text.provider, FontWeight.Bold)
                if (!narrow) {
                    HSpace(8)
                    T(Fmt.dayMonth(v.day), 13, Pal.sub.provider)
                }
            }
            VSpace(6)
        }
        when (v.kind) {
            Kind.HOLIDAY -> Box(GlanceModifier.padding(horizontal = 4.dp)) {
                Column {
                    val name = v.holidayTitle?.ifBlank { null } ?: context.getString(R.string.w_holidays)
                    T(name, fitSize(name, LocalSize.current.width.value - 32, 22, 12), Pal.text.provider, FontWeight.Bold, 2)
                    v.holidayUntil?.let { T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(it)), 13, Pal.sub.provider) }
                }
            }
            Kind.EMPTY -> Box(GlanceModifier.padding(horizontal = 4.dp)) { T(context.getString(R.string.w_no_lessons), 15, Pal.sub.provider, FontWeight.Medium) }
            else -> LazyColumn(GlanceModifier.fillMaxSize()) {
                items(rows.size) { i ->
                    val r = rows[i]
                    val e = r.entry
                    if (e == null) {
                        Row(GlanceModifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 2.dp).clickable(tap), verticalAlignment = Alignment.Vertical.CenterVertically) {
                            if (!narrow) Box(GlanceModifier.width(44.dp)) {}
                            T(context.getString(R.string.w_break, r.minutes), 11, Pal.sub.provider)
                        }
                    } else {
                        val running = v.current === e || (v.isToday && e.isSlot && now >= e.start && now < e.endOrDefault)
                        val base = GlanceModifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp).clickable(tap)
                        val surface = if (running) base.background(Pal.muted.provider).cornerRadius(14.dp) else base
                        if (narrow) {
                            // Narrow and tall: the time sits over the title, so the title gets the whole width.
                            Column(surface) {
                                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                    T(Fmt.hm(e.start), 11, if (running) accent else if (e.isTest) Pal.test.provider else Pal.sub.provider, FontWeight.Medium)
                                    if (e.isTest) {
                                        HSpace(6)
                                        T(context.getString(R.string.w_test), 11, Pal.test.provider, FontWeight.Medium)
                                    }
                                }
                                T(breakable(e.title), 13, Pal.text.provider, FontWeight.Medium, 2)
                                e.testName?.let { T(it, 11, Pal.test.provider) }
                                e.place?.let { T(it, 11, Pal.sub.provider) }
                            }
                        } else Row(surface, verticalAlignment = Alignment.Vertical.CenterVertically) {
                            Box(GlanceModifier.width(44.dp)) { T(Fmt.hm(e.start), 12, if (running) accent else if (e.isTest) Pal.test.provider else Pal.sub.provider, FontWeight.Medium) }
                            Column(GlanceModifier.defaultWeight()) {
                                Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                                    if (e.isEvent) {
                                        Dot(Pal.event.provider, 6); HSpace(5)
                                    }
                                    T(breakable(e.title), 14, Pal.text.provider, FontWeight.Medium)
                                    if (e.isTest) {
                                        HSpace(6)
                                        T(context.getString(R.string.w_test), 11, Pal.test.provider, FontWeight.Medium)
                                    }
                                }
                                e.testName?.let { T(it, 11, Pal.test.provider) }
                                val line = listOfNotNull(e.place, if (e.isSlot) e.teacher else null).joinToString(", ")
                                if (line.isNotEmpty()) T(line, 11, Pal.sub.provider)
                            }
                            if (running) {
                                HSpace(6)
                                T(context.getString(R.string.w_now), 11, accent, FontWeight.Medium)
                            }
                        }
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

/** Lets a long title break after its hyphens and slashes, not in the middle of a word. */
private fun breakable(title: String) = title.replace("-", "-\u200B").replace("/", "/\u200B")
