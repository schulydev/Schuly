package com.schuly.app.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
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
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import com.schuly.app.R

private const val ACTIONS_PREFS = "schuly_widget_actions"

fun savedAction(context: Context, appWidgetId: Int): Shortcut = Shortcut.of(context.getSharedPreferences(ACTIONS_PREFS, Context.MODE_PRIVATE).getString("action_$appWidgetId", null))

fun saveAction(context: Context, appWidgetId: Int, which: Shortcut) = context.getSharedPreferences(ACTIONS_PREFS, Context.MODE_PRIVATE).edit().putString("action_$appWidgetId", which.name).apply()

fun shortcutLabel(context: Context, which: Shortcut): String = context.getString(
    when (which) {
        Shortcut.STUDENT_ID -> R.string.w_student_id_short
        Shortcut.AUTHENTICATOR -> R.string.w_authenticator
        Shortcut.REPORT_ABSENCE -> R.string.w_report_absence
        Shortcut.TIMETABLE -> R.string.w_timetable
    },
)

/** The shortcuts this school offers. */
fun availableShortcuts(s: Snapshot): List<Shortcut> = Shortcut.values().filter {
    when (it) {
        Shortcut.STUDENT_ID -> !s.signedIn || s.studentIdAvailable
        Shortcut.REPORT_ABSENCE -> !s.signedIn || s.absencesAvailable
        else -> true
    }
}

/** One tap to the Lernendenausweis page of the app. The card itself, its QR code and its content never reach the home screen. */
class StudentIdWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = load(context)
        provideContent {
            if (!snapshot.signedIn) OpenSchuly(context, snapshot) else StudentIdCard(context, snapshot)
        }
    }
}

@Composable
private fun StudentIdCard(context: Context, s: Snapshot) {
    val ink = Ink.of(context, s)
    val medium = fit() != Fit.SMALL
    Frame(link(context, "studentId"), bg = if (medium) Pal.idCard else Pal.card) {
        if (!medium) {
            Column(GlanceModifier.fillMaxSize()) {
                Img(Glyphs.draw(context, Shortcut.STUDENT_ID, 28f, ink.text))
                Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
                T(context.getString(R.string.w_student_id_short), 16, Pal.text.provider, FontWeight.Bold, 2)
                s.studentName?.let { T(it, 12, Pal.sub.provider) }
            }
        } else {
            Row(GlanceModifier.fillMaxSize()) {
                Column(GlanceModifier.defaultWeight().fillMaxHeight()) {
                    T(context.getString(R.string.w_student_id), 12, Pal.sub.provider, FontWeight.Medium)
                    Box(GlanceModifier.defaultWeight().fillMaxWidth()) {}
                    s.studentName?.let { T(it, 20, Pal.text.provider, FontWeight.Bold, 2) }
                    s.school?.let { T(it, 13, Pal.sub.provider, lines = 2) }
                }
                Img(Glyphs.draw(context, Shortcut.STUDENT_ID, 26f, ink.sub))
            }
        }
    }
}

/** Small: one action of the student's choice. Medium: the four round buttons. */
class ActionsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val snapshot = load(context)
        val chosen = savedAction(context, GlanceAppWidgetManager(context).getAppWidgetId(id))
        provideContent {
            if (!snapshot.signedIn) OpenSchuly(context, snapshot) else Actions(context, snapshot, chosen)
        }
    }
}

@Composable
private fun Round(context: Context, s: Snapshot, which: Shortcut, size: Int) {
    val ink = Ink.of(context, s)
    Column(GlanceModifier.width((size + 14).dp).clickable(link(context, which.path)), horizontalAlignment = Alignment.Horizontal.CenterHorizontally) {
        Box(GlanceModifier.width(size.dp).height(size.dp).background(Pal.muted.provider).cornerRadius((size / 2).dp), contentAlignment = Alignment.Center) {
            Img(Glyphs.draw(context, which, size * 0.44f, ink.text))
        }
        VSpace(6)
        androidx.glance.text.Text(shortcutLabel(context, which), style = androidx.glance.text.TextStyle(color = Pal.text.provider, fontSize = 11.sp, fontWeight = FontWeight.Medium, textAlign = androidx.glance.text.TextAlign.Center), maxLines = 2)
    }
}

@Composable
private fun Actions(context: Context, s: Snapshot, chosen: Shortcut) {
    Frame(link(context, if (fit() == Fit.SMALL) chosen.path else "home"), padding = 10) {
        if (fit() == Fit.SMALL) {
            Box(GlanceModifier.fillMaxSize(), contentAlignment = Alignment.Center) { Round(context, s, chosen, 58) }
        } else {
            Row(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
                availableShortcuts(s).forEach { which ->
                    Box(GlanceModifier.defaultWeight().fillMaxHeight(), contentAlignment = Alignment.Center) { Round(context, s, which, 52) }
                }
            }
        }
    }
}
