package com.schuly.app.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.provideContent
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

class GradesWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = load(context)
        provideContent {
            if (!snapshot.signedIn) OpenSchuly(context, snapshot) else Grades(context, snapshot)
        }
    }
}

@Composable
private fun Grades(context: Context, s: Snapshot) {
    val ink = Ink.of(context, s)
    Frame(link(context, "grades")) {
        if (s.average == null && s.subjects.isEmpty()) {
            Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                T(context.getString(R.string.w_semester_average), 12, Pal.sub.provider, FontWeight.Medium)
                VSpace(2)
                T(context.getString(R.string.w_no_grades), 16, Pal.text.provider, FontWeight.Bold, 2)
            }
        } else when (fit()) {
            Fit.SMALL -> Column(GlanceModifier.fillMaxSize()) {
                T(context.getString(R.string.w_semester_average), 12, Pal.sub.provider, FontWeight.Medium)
                s.average?.let { Img(Charts.number(context, oneDecimal(it), 46f, ink.text)) }
                Box(GlanceModifier.defaultWeight().fillMaxWidth(), contentAlignment = Alignment.BottomStart) {
                    if (s.trend.size > 1) Img(Charts.sparkline(context, s.trend, LocalSize.current.width.value - 28, 40f, ink.accent), GlanceModifier.fillMaxWidth().height(40.dp))
                }
            }
            Fit.MEDIUM -> Row(GlanceModifier.fillMaxSize()) {
                Column(GlanceModifier.width(104.dp).fillMaxHeight()) {
                    T(context.getString(R.string.w_semester_average), 12, Pal.sub.provider, FontWeight.Medium)
                    s.average?.let { Img(Charts.number(context, oneDecimal(it), 46f, ink.text)) }
                    Box(GlanceModifier.defaultWeight().fillMaxWidth(), contentAlignment = Alignment.BottomStart) {
                        if (s.trend.size > 1) Img(Charts.sparkline(context, s.trend, 100f, 30f, ink.accent), GlanceModifier.fillMaxWidth().height(30.dp))
                    }
                }
                HSpace(18)
                val rows = (((LocalSize.current.height.value - 28) / 46).toInt()).coerceIn(1, 3)
                Column(GlanceModifier.defaultWeight().fillMaxHeight(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                    s.newest.take(rows).forEachIndexed { i, g ->
                        if (i > 0) VSpace(8)
                        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                            Column(GlanceModifier.defaultWeight()) {
                                T(g.title, 13, Pal.text.provider, FontWeight.Medium)
                                if (g.subject.isNotEmpty()) T(g.subject, 11, Pal.sub.provider)
                            }
                            HSpace(6)
                            Img(Charts.pill(context, gradeLabel(g.score), tone(g.score), ink, 22f))
                        }
                    }
                }
            }
            Fit.LARGE -> Column(GlanceModifier.fillMaxSize()) {
                Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                    s.average?.let { Img(Charts.number(context, oneDecimal(it), 36f, ink.text)) }
                    HSpace(10)
                    Column(GlanceModifier.defaultWeight()) {
                        T(context.getString(R.string.w_semester_average), 12, Pal.sub.provider, FontWeight.Medium)
                        s.gradeLabel?.let { T(it, 12, Pal.sub.provider) }
                    }
                    if (s.trend.size > 1) Img(Charts.sparkline(context, s.trend, 70f, 30f, ink.accent))
                }
                VSpace(6)
                val size = LocalSize.current
                if (s.subjects.isNotEmpty()) Img(Charts.gradeChart(context, s.subjects, size.width.value - 28, size.height.value - 28 - 50, ink), GlanceModifier.fillMaxWidth().padding(top = 2.dp))
            }
        }
    }
}
