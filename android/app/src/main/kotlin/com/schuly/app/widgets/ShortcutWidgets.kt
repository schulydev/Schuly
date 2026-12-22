package com.schuly.app.widgets

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalSize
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

fun savedAction(context: Context, appWidgetId: Int): Shortcut = Shortcut.of(context.getSharedPreferences(ACTIONS_PREFS, Context.MODE_PRIVATE).getString("action_$appWidgetId", null) ?: Shortcut.AUTHENTICATOR.name)

fun saveAction(context: Context, appWidgetId: Int, which: Shortcut) = context.getSharedPreferences(ACTIONS_PREFS, Context.MODE_PRIVATE).edit().putString("action_$appWidgetId", which.name).apply()

/** The short one-line label under a round button. */
fun shortcutLabel(context: Context, which: Shortcut): String = context.getString(
    when (which) {
        Shortcut.STUDENT_ID -> R.string.w_action_id
        Shortcut.AUTHENTICATOR -> R.string.w_action_codes
        Shortcut.REPORT_ABSENCE -> R.string.w_action_absence
        Shortcut.TIMETABLE -> R.string.w_action_timetable
    },
)

/** The full name, for the configuration screen. */
fun shortcutName(context: Context, which: Shortcut): String = context.getString(
    when (which) {
        Shortcut.STUDENT_ID -> R.string.w_student_id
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

private fun schoolYear(ms: Long): String {
    val d = dayOf(ms, zone())
    val start = if (d.monthValue >= 8) d.year else d.year - 1
    return "$start/${((start + 1) % 100).toString().padStart(2, '0')}"
}

/** The app's card face, as a picture: its gradient, hairline and the accent's light in the corner, with the name and school on it. */
@Composable
private fun StudentIdCard(context: Context, s: Snapshot) {
    val size = LocalSize.current
    val medium = LocalSize.current.width >= 200.dp
    val face = Charts.idFace(
        context, size.width.value, size.height.value,
        label = context.getString(R.string.w_student_id).uppercase(),
        year = schoolYear(System.currentTimeMillis()),
        name = s.studentName,
        school = if (medium) s.school else null,
        nameSp = if (medium) 20f else 15f,
    )
    Box(GlanceModifier.fillMaxSize().clickable(link(context, "studentId"))) {
        Pic(face, accentOf(s), describe = (s.studentName ?: "") + ", " + context.getString(R.string.w_student_id))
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
    Column(GlanceModifier.width((size + 14).dp).clickable(link(context, which.path)), horizontalAlignment = Alignment.Horizontal.CenterHorizontally) {
        Box(GlanceModifier.width(size.dp).height(size.dp).background(Pal.muted.provider).cornerRadius((size / 2).dp), contentAlignment = Alignment.Center) {
            Pic(Glyphs.layers(context, which, size * 0.44f), accentOf(s))
        }
        VSpace(6)
        T(shortcutLabel(context, which), 11, Pal.text.provider, FontWeight.Medium)
    }
}

@Composable
private fun Actions(context: Context, s: Snapshot, chosen: Shortcut) {
    Frame(link(context, if (LocalSize.current.width < 200.dp) chosen.path else "home"), padding = 10) {
        if (LocalSize.current.width < 200.dp) {
            Box(GlanceModifier.fillMaxSize(), contentAlignment = Alignment.Center) { Round(context, s, chosen, 58) }
        } else {
            // One line of round buttons, as a group in the middle.
            Row(GlanceModifier.fillMaxSize(), horizontalAlignment = Alignment.Horizontal.CenterHorizontally, verticalAlignment = Alignment.Vertical.CenterVertically) {
                availableShortcuts(s).forEach { which -> Round(context, s, which, 52) }
            }
        }
    }
}
