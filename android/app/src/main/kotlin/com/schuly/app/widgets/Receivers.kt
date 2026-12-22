package com.schuly.app.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import java.util.concurrent.Executors

private val worker = Executors.newSingleThreadExecutor()

/** Drawing takes a moment, so a receiver does it off the main thread and tells the system when it is done. */
private fun BroadcastReceiver.offMain(work: () -> Unit) {
    val pending: BroadcastReceiver.PendingResult? = goAsync()
    worker.execute {
        try {
            work()
        } catch (e: Exception) {
            Log.w("SchulyWidgets", "not drawn", e)
        } finally {
            pending?.finish()
        }
    }
}

private fun placed(context: Context): IntArray {
    val manager = AppWidgetManager.getInstance(context)
    return PRESETS.keys.flatMap { manager.getAppWidgetIds(ComponentName(context, it)).toList() }.toIntArray()
}

/**
 * Arms one inexact alarm at the next moment the content changes (a lesson starting or ending, midnight, every ten minutes while
 * a lesson runs). An inexact alarm needs no permission; the system may move it a little, which a widget can bear.
 */
fun schedule(context: Context) {
    val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    val intent = PendingIntent.getBroadcast(context, 0, Intent(context, WidgetTickReceiver::class.java).setAction(ACTION_TICK), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    if (placed(context).isEmpty()) return alarms.cancel(intent)
    alarms.set(AlarmManager.RTC, nextBoundary(load(context).agenda, System.currentTimeMillis(), java.time.ZoneId.systemDefault()) + 1_000, intent)
}

const val ACTION_TICK = "com.schuly.app.widgets.TICK"

/** The alarm, and the broadcasts after which the widgets show something else: boot, time, time zone, date, language, an app update. */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = offMain {
        Render.update(context, placed(context))
        schedule(context)
    }
}

/** Every entry of the launcher's widget list. What it is about and how it starts out stands in [PRESETS]. */
abstract class SchulyReceiver : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = offMain {
        Render.update(context, ids)
        schedule(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) = offMain { Render.update(context, intArrayOf(id)) }

    override fun onDeleted(context: Context, ids: IntArray) = Configs.remove(context, ids)

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) = Configs.move(context, oldIds, newIds)
}

class TodayWidgetReceiver : SchulyReceiver()
class LessonWidgetReceiver : SchulyReceiver()
class GradesWidgetReceiver : SchulyReceiver()
class AverageWidgetReceiver : SchulyReceiver()
class UpcomingWidgetReceiver : SchulyReceiver()
class CountdownWidgetReceiver : SchulyReceiver()
class StudentIdWidgetReceiver : SchulyReceiver()
class ActionWidgetReceiver : SchulyReceiver()
class ActionsWidgetReceiver : SchulyReceiver()
