package com.schuly.app.widgets

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout

/**
 * Dev builds only. Hosts a widget at exact sizes on a plain backdrop, so every size can be looked at and photographed the same way:
 * `am start -n .../.widgets.WidgetShotActivity --es widget Today --es sizes 150x150,320x150 --ez light false`.
 * The first run asks to allow binding widgets; tick "always allow".
 */
class WidgetShotActivity : Activity() {
    private lateinit var host: AppWidgetHost

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val name = intent.getStringExtra("widget") ?: "Today"
        // Rows are separated by "," and the sizes inside a row by "+": 150x150+150x320,320x150.
        val rows = (intent.getStringExtra("sizes") ?: "150x150,320x150,320x320").split(",").map { row -> row.split("+").map { it.split("x").let { p -> p[0].toInt() to p[1].toInt() } } }
        val light = intent.getBooleanExtra("light", false)
        val d = resources.displayMetrics.density
        fun px(v: Int) = (v * d).toInt()

        host = AppWidgetHost(this, 1)
        host.startListening()
        val manager = AppWidgetManager.getInstance(this)
        val receiver = Class.forName("com.schuly.app.widgets.${name}WidgetReceiver")
        val provider = ComponentName(this, receiver)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(if (light) 0xFFB9BDC9.toInt() else 0xFF1B1D24.toInt())
            setPadding(px(10), px(48), px(10), px(10))
        }
        for (row in rows) {
            val line = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL }
            for ((w, h) in row) {
                val id = host.allocateAppWidgetId()
                if (!manager.bindAppWidgetIdIfAllowed(id, provider)) {
                    // Ask once (tick "always allow"), then every later run binds without asking.
                    startActivityForResult(Intent(AppWidgetManager.ACTION_APPWIDGET_BIND).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id).putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER, provider), 1)
                    return
                }
                val view = host.createView(this, id, manager.getAppWidgetInfo(id))
                view.updateAppWidgetSize(Bundle(), w, h, w, h)
                val frame = FrameLayout(this)
                frame.addView(view, FrameLayout.LayoutParams(px(w), px(h)))
                line.addView(frame, LinearLayout.LayoutParams(px(w), px(h)).apply { rightMargin = px(10) })
            }
            root.addView(line, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply { bottomMargin = px(10) })
        }
        setContentView(root)
        window.statusBarColor = Color.TRANSPARENT
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        recreate()
    }

    override fun onDestroy() {
        host.stopListening()
        host.deleteHost()
        super.onDestroy()
    }
}
