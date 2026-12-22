package com.schuly.app.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.schuly.app.MainActivity
import com.schuly.app.R
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import kotlin.math.min
import kotlin.math.sqrt

/** The corner every widget has, as the launcher's own. */
const val CORNER = 24f

fun load(context: Context): Snapshot = Snapshot.parse(context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(SNAPSHOT_KEY, null)) ?: Snapshot.SIGNED_OUT

fun isNight(context: Context) = (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

/** The tap target: the app on a screen, through home_widget's launch URI. */
private fun link(context: Context, path: String): PendingIntent = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("schulywidget://open/$path"))

object Render {
    /**
     * Draws one widget [w] by [h] dp large. A larger system font enlarges everything together, so nothing is cut off. [most] bounds the
     * pixels of one mask.
     */
    fun draw(context: Context, family: Family, config: Config, snapshot: Snapshot, w: Float, h: Float, now: Long = System.currentTimeMillis(), most: Float = Float.MAX_VALUE): Pair<Pen, String> {
        val zoom = zoom(context, w, h)
        val density = context.resources.displayMetrics.density
        val px = min(density, sqrt(most / (w * h)))
        val pen = Pen(context, w / zoom, h / zoom, px * zoom)
        pen.corner = CORNER / zoom
        var tap = "home"
        // What runs to the edge stays inside the card.
        pen.clipped(0f, 0f, pen.w, pen.h, pen.corner) { tap = paint(family, pen, Scene(context, snapshot, config, now)) }
        return pen to tap
    }

    /** How much larger than in dp everything is drawn: by the system's font size, and on a widget that fills a page. */
    fun zoom(context: Context, w: Float, h: Float) = context.resources.configuration.fontScale.coerceIn(0.9f, 1.3f) * min(w / 340, h / 430).coerceIn(1f, 1.25f)

    /** Draws and shows the widgets [ids]. */
    fun update(context: Context, ids: IntArray) {
        val manager = AppWidgetManager.getInstance(context)
        val snapshot = load(context)
        for (id in ids) {
            val info = manager.getAppWidgetInfo(id) ?: continue
            val preset = presetOf(info.provider.className)
            manager.updateAppWidget(id, views(context, preset, Configs.load(context, id, preset), snapshot, manager.getAppWidgetOptions(id)))
        }
    }

    /** The sizes the launcher shows the widget at, upright first. */
    fun sizes(options: Bundle?, preset: Preset): List<SizeF> {
        if (Build.VERSION.SDK_INT >= 31) {
            @Suppress("DEPRECATION")
            val all = options?.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            if (!all.isNullOrEmpty()) return all.filter { it.width > 0 && it.height > 0 }.distinct().take(8).ifEmpty { listOf(SizeF(preset.width.toFloat(), preset.height.toFloat())) }
        }
        fun o(key: String) = options?.getInt(key, 0) ?: 0
        val upright = SizeF(o(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).toFloat(), o(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).toFloat())
        val flat = SizeF(o(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH).toFloat(), o(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT).toFloat())
        return if (upright.width > 0 && upright.height > 0 && flat.width > 0 && flat.height > 0) listOf(upright, flat).distinct() else listOf(SizeF(preset.width.toFloat(), preset.height.toFloat()))
    }

    private fun views(context: Context, preset: Preset, config: Config, snapshot: Snapshot, options: Bundle?): RemoteViews {
        val sizes = sizes(options, preset)
        // The system refuses a widget whose pictures take more than one and a half screens of memory (6 bytes a pixel). A size takes
        // about four full masks of one byte; on a very large widget the masks get coarser rather than the widget failing.
        val screen = context.resources.displayMetrics.let { it.widthPixels.toFloat() * it.heightPixels }
        val each = screen * 6 * 0.9f / sizes.size
        val drawn = sizes.map { size ->
            val full = one(context, preset, config, snapshot, size, screen)
            if (full.second <= each) full.first else one(context, preset, config, snapshot, size, screen * (each / full.second) * 0.9f * min(1f, size.width * size.height * context.resources.displayMetrics.density.let { it * it } / screen)).first
        }
        if (drawn.size == 1) return drawn[0]
        if (Build.VERSION.SDK_INT >= 31) return RemoteViews(sizes.zip(drawn).toMap())
        return RemoteViews(drawn[1], drawn[0])
    }

    /** The views of one size, and the bytes its pictures take. */
    private fun one(context: Context, preset: Preset, config: Config, snapshot: Snapshot, size: SizeF, most: Float): Pair<RemoteViews, Float> {
        val (pen, tap) = draw(context, preset.family, config, snapshot, size.width, size.height, most = most)
        val skin = Skin(config, snapshot)
        val name = context.packageName
        val rv = RemoteViews(name, R.layout.widget_root)
        rv.setContentDescription(android.R.id.background, pen.spoken.joinToString(", "))
        rv.setOnClickPendingIntent(android.R.id.background, link(context, tap))
        rv.setViewVisibility(R.id.w_card, if (pen.card) View.VISIBLE else View.GONE)
        tint(context, rv, R.id.w_card, Tok.CARD, skin)
        rv.setInt(R.id.w_card, "setImageAlpha", config.opacity * 255 / 100)
        rv.removeAllViews(R.id.w_art)
        var bytes = 0f
        val scale = context.resources.displayMetrics.density * size.width / pen.pixelWidth
        for (m in pen.masks()) {
            val layer = RemoteViews(name, R.layout.widget_layer)
            // At its own size, so a launcher that is a few dp off with the size it reports cannot distort it.
            layer.setImageViewBitmap(R.id.w_mask, m.bitmap.apply { density = (context.resources.displayMetrics.densityDpi / scale).toInt() })
            layer.setViewPadding(R.id.w_mask, (m.left * scale).toInt(), (m.top * scale).toInt(), 0, 0)
            tint(context, layer, R.id.w_mask, m.tok, skin)
            if (m.tok == Tok.CARD) layer.setInt(R.id.w_mask, "setImageAlpha", config.opacity * 255 / 100)
            rv.addView(R.id.w_art, layer)
            bytes += m.bitmap.allocationByteCount
        }
        rv.removeAllViews(R.id.w_taps)
        for (row in pen.taps) {
            val line = RemoteViews(name, R.layout.widget_tap_row)
            line.removeAllViews(R.id.w_tap_row)
            for (path in row) line.addView(R.id.w_tap_row, RemoteViews(name, R.layout.widget_tap).apply { setOnClickPendingIntent(R.id.w_tap, link(context, path)) })
            rv.addView(R.id.w_taps, line)
        }
        return rv to bytes
    }

    /** From Android 12 on the system picks the colour itself when the theme switches; before, the widget is drawn again. */
    private fun tint(context: Context, rv: RemoteViews, view: Int, tok: Tok, skin: Skin) {
        if (Build.VERSION.SDK_INT >= 31) rv.setColorStateList(view, "setImageTintList", ColorStateList.valueOf(skin.color(tok, false)), ColorStateList.valueOf(skin.color(tok, true)))
        else rv.setInt(view, "setColorFilter", skin.color(tok, isNight(context)))
    }
}
