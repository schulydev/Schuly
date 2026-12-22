package com.schuly.app.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Every widget the app has: the receivers the app reloads after a new snapshot, and the ones the clock reloads. */
private val RECEIVERS = listOf(TodayWidgetReceiver::class.java, GradesWidgetReceiver::class.java, UpcomingWidgetReceiver::class.java, StudentIdWidgetReceiver::class.java, ActionsWidgetReceiver::class.java)

private fun widgets(): List<GlanceAppWidget> = listOf(TodayWidget(), GradesWidget(), UpcomingWidget(), StudentIdWidget(), ActionsWidget())

/** Redraws every placed widget and arms the next alarm. */
suspend fun refreshAll(context: Context) {
    widgets().forEach { it.updateAll(context) }
    schedule(context)
}

private fun placed(context: Context): Boolean {
    val manager = AppWidgetManager.getInstance(context)
    return RECEIVERS.any { manager.getAppWidgetIds(ComponentName(context, it)).isNotEmpty() }
}

/**
 * Arms one inexact alarm at the next moment the content changes (a lesson starting or ending, midnight, every ten minutes while
 * a lesson runs). An inexact alarm needs no permission; the system may move it a little, which a widget can bear.
 */
fun schedule(context: Context) {
    val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val intent = PendingIntent.getBroadcast(context, 0, Intent(context, WidgetTickReceiver::class.java).setAction(ACTION_TICK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    if (!placed(context)) {
        alarms.cancel(intent)
        return
    }
    val now = System.currentTimeMillis()
    val agenda = load(context).agenda
    val at = nextBoundary(agenda, now, zone()) + 1_000
    alarms.set(AlarmManager.RTC, at, intent)
}

const val ACTION_TICK = "com.schuly.app.widgets.TICK"

/** The alarm, and the broadcasts after which the widgets show something else: boot, time, time zone, date, language, an app update. */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        CoroutineScope(Dispatchers.Default).launch {
            try {
                refreshAll(context.applicationContext)
            } finally {
                pending.finish()
            }
        }
    }
}

abstract class SchulyReceiver : GlanceAppWidgetReceiver() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        schedule(context)
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        schedule(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { context.getSharedPreferences("schuly_widget_actions", Context.MODE_PRIVATE).edit().remove("action_$it").apply() }
    }
}

class TodayWidgetReceiver : SchulyReceiver() { override val glanceAppWidget: GlanceAppWidget = TodayWidget() }
class GradesWidgetReceiver : SchulyReceiver() { override val glanceAppWidget: GlanceAppWidget = GradesWidget() }
class UpcomingWidgetReceiver : SchulyReceiver() { override val glanceAppWidget: GlanceAppWidget = UpcomingWidget() }
class StudentIdWidgetReceiver : SchulyReceiver() { override val glanceAppWidget: GlanceAppWidget = StudentIdWidget() }
class ActionsWidgetReceiver : SchulyReceiver() { override val glanceAppWidget: GlanceAppWidget = ActionsWidget() }
