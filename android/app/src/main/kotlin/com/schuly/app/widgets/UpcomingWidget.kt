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
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import com.schuly.app.R
import java.time.LocalDate

class UpcomingWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = load(context)
        val now = System.currentTimeMillis()
        provideContent {
            if (!snapshot.signedIn) OpenSchuly(context, snapshot) else Upcoming(context, snapshot, now)
        }
    }
}

internal fun kindColor(type: String) = when (type) {
    "test" -> Pal.test.provider
    "event" -> Pal.event.provider
    else -> Pal.holiday.provider
}

internal fun kindName(context: Context, type: String) = context.getString(
    when (type) {
        "test" -> R.string.w_test
        "event" -> R.string.w_event
        else -> R.string.w_holiday
    },
)

@Composable
private fun Upcoming(context: Context, s: Snapshot, now: Long) {
    val today = dayOf(now, zone())
    // Tests of today that are still to come count for the small widget; the list starts tomorrow, as on Home.
    val nextTest = s.agenda.filter { it.isTest && it.start > now }.minByOrNull { it.start }
    val list = s.upcoming.filter { dayOf(it.end ?: it.start, zone()) >= today }
    val tap = link(context, "timetable" + (list.firstOrNull()?.let { "?day=${dayOf(it.start, zone())}" } ?: ""))
    Frame(tap) {
        when (fit()) {
            Fit.SMALL -> {
                val first = nextTest?.let { Coming(it.type, it.title, it.place, it.start, it.end) } ?: list.firstOrNull()
                if (first == null) Empty(context, s.ranOut(now)) else Next(context, s, first, today)
            }
            else -> {
                val max = if (fit() == Fit.MEDIUM) 2 else (((LocalSize.current.height.value - 28) / 56).toInt()).coerceIn(1, 6)
                val narrow = LocalSize.current.width < 200.dp
                if (list.isEmpty()) Empty(context, s.ranOut(now)) else Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                    list.take(max).forEachIndexed { i, c ->
                        if (i > 0) VSpace(12)
                        ComingRow(context, c, today, narrow)
                    }
                }
            }
        }
    }
}

@Composable
private fun Empty(context: Context, ranOut: Boolean) {
    Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
        T(context.getString(if (ranOut) R.string.w_open_schuly else R.string.w_nothing_coming), 15, Pal.sub.provider, FontWeight.Medium, 2)
    }
}

@Composable
private fun Next(context: Context, s: Snapshot, c: Coming, today: LocalDate) {
    val days = daysBetween(today, dayOf(c.start, zone()))
    Column(GlanceModifier.fillMaxSize()) {
        T(kindName(context, c.type), 12, kindColor(c.type), FontWeight.Medium)
        VSpace(3)
        val title = fitTitle(context, c.title, LocalSize.current.width.value - 28, 16, 12)
        T(title.text, title.sp, Pal.text.provider, FontWeight.Bold, title.lines)
        Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
        if (c.type == "holiday" && days <= 0 && c.end != null) {
            T(context.getString(R.string.w_holiday_until, Fmt.dayMonth(dayOf(c.end - 1, zone()))), 16, Pal.text.provider, FontWeight.Bold)
        } else if (days >= 2) {
            Row(verticalAlignment = Alignment.Vertical.Bottom) {
                Pic(Charts.number(context, days.toString(), 40f), accentOf(s))
                HSpace(6)
                T(context.getString(R.string.w_days_label), 13, Pal.sub.provider, FontWeight.Medium)
            }
        } else {
            T(daysLeft(context, days).replaceFirstChar { it.uppercase() }, 22, Pal.text.provider, FontWeight.Bold)
        }
    }
}

@Composable
internal fun ComingRow(context: Context, c: Coming, today: LocalDate, narrow: Boolean) {
    val day = dayOf(c.start, zone())
    val days = daysBetween(today, day)
    Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Vertical.CenterVertically) {
        Column(GlanceModifier.width(if (narrow) 34.dp else 40.dp).height(44.dp).background(Pal.muted.provider).cornerRadius(12.dp), verticalAlignment = Alignment.Vertical.CenterVertically, horizontalAlignment = Alignment.Horizontal.CenterHorizontally) {
            T(Fmt.weekdayShort(day).uppercase(), 9, Pal.sub.provider, FontWeight.Medium)
            T(day.dayOfMonth.toString(), 17, Pal.text.provider, FontWeight.Bold)
        }
        HSpace(if (narrow) 7 else 10)
        Column(GlanceModifier.defaultWeight()) {
            Row(verticalAlignment = Alignment.Vertical.CenterVertically) {
                if (c.type == "holiday") {
                    Dot(Pal.holiday.provider, 6)
                    HSpace(5)
                }
                val name = c.title.ifBlank { kindName(context, c.type) }
                val room = LocalSize.current.width.value - 28 - 34 - 7 - (if (c.type == "holiday") 11 else 0)
                val title = if (narrow) fitTitle(context, name, room, 12, 10, bold = false) else Fitted(name, 14, 1)
                T(title.text, title.sp, Pal.text.provider, FontWeight.Medium, title.lines)
            }
            if (narrow) T(daysLeft(context, days), 11, kindColor(c.type))
            val sub = if (c.type == "holiday") c.end?.let { Fmt.dayMonth(dayOf(it - 1, zone())) }?.let { context.getString(R.string.w_holiday_until, it) } else listOfNotNull(Fmt.hm(c.start), c.place).joinToString(", ")
            if (!sub.isNullOrEmpty() && !narrow) T(sub, 11, Pal.sub.provider)
        }
        if (!narrow) HSpace(6)
        if (!narrow) Column(horizontalAlignment = Alignment.Horizontal.End) {
            T(kindName(context, c.type), 11, kindColor(c.type), FontWeight.Medium)
            T(daysLeft(context, days), 11, Pal.sub.provider)
        }
    }
}
