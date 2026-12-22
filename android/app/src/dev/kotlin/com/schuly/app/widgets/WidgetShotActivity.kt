package com.schuly.app.widgets

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Bitmap
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import java.io.File
import kotlin.concurrent.thread

/**
 * Dev builds only. Hosts widgets at exact sizes on a plain backdrop, through the system like a launcher does, so every size and setting
 * can be looked at: `am start -n .../.widgets.WidgetShotActivity --es spec 'Grades 170x100 {"view":"graph"}|Action 80x100'`.
 * The first run asks to allow binding widgets; tick "always allow". With `--ez previews true` it writes the pictures for the
 * launcher's widget list to the app's files instead.
 */
class WidgetShotActivity : Activity() {
    private lateinit var host: AppWidgetHost

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        host = AppWidgetHost(this, 1)
        if (intent.getBooleanExtra("previews", false)) return previews()
        val light = intent.getBooleanExtra("light", false)
        val d = resources.displayMetrics.density
        fun px(v: Int) = (v * d).toInt()
        host.startListening()
        val manager = AppWidgetManager.getInstance(this)
        // Widgets flow from left to right and wrap.
        val root = object : ViewGroup(this) {
            override fun onMeasure(w: Int, h: Int) { setMeasuredDimension(MeasureSpec.getSize(w), MeasureSpec.getSize(h)); for (i in 0 until childCount) getChildAt(i).let { it.measure(MeasureSpec.makeMeasureSpec(it.layoutParams.width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(it.layoutParams.height, MeasureSpec.EXACTLY)) } }
            override fun onLayout(c: Boolean, l: Int, t: Int, r: Int, b: Int) {
                var x = px(8); var y = px(44); var row = 0
                for (i in 0 until childCount) {
                    val v = getChildAt(i)
                    if (x + v.measuredWidth > width) { x = px(8); y += row + px(8); row = 0 }
                    v.layout(x, y, x + v.measuredWidth, y + v.measuredHeight)
                    x += v.measuredWidth + px(8); row = maxOf(row, v.measuredHeight)
                }
            }
        }
        root.setBackgroundColor(if (light) 0xFFB9BDC9.toInt() else 0xFF343A4A.toInt())
        for (item in intent.getStringExtra("spec").orEmpty().split("|")) {
            val (name, size) = item.trim().split(" ", limit = 3)
            val json = item.trim().split(" ", limit = 3).getOrNull(2)
            val (w, h) = size.split("x").map { it.toInt() }
            val provider = ComponentName(this, Class.forName("com.schuly.app.widgets.${name}WidgetReceiver"))
            val id = host.allocateAppWidgetId()
            if (!manager.bindAppWidgetIdIfAllowed(id, provider)) {
                startActivityForResult(Intent(AppWidgetManager.ACTION_APPWIDGET_BIND).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id).putExtra(AppWidgetManager.EXTRA_APPWIDGET_PROVIDER, provider), 1)
                return
            }
            Configs.save(this, id, Config.parse(json, presetOf(provider.className).config))
            val view = host.createView(this, id, manager.getAppWidgetInfo(id))
            view.setPadding(0, 0, 0, 0)
            view.updateAppWidgetOptions(Bundle().apply { putParcelableArrayList(AppWidgetManager.OPTION_APPWIDGET_SIZES, arrayListOf(SizeF(w.toFloat(), h.toFloat()))) })
            root.addView(FrameLayout(this).apply { addView(view, FrameLayout.LayoutParams(px(w), px(h))) }, ViewGroup.LayoutParams(px(w), px(h)))
            thread { Render.update(applicationContext, intArrayOf(id)) }
        }
        setContentView(root)
        window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
    }

    private fun previews() {
        val snapshot = load(this)
        for ((receiver, preset) in PRESETS) for (night in listOf(false, true)) {
            // The demo's next test is today; a countdown is better shown with a number.
            val config = if (receiver == CountdownWidgetReceiver::class.java) preset.config.copy(tests = false) else preset.config
            val pen = Render.draw(this, preset.family, config, snapshot, preset.width.toFloat(), preset.height.toFloat()).first
            val name = "preview_" + receiver.simpleName.removeSuffix("WidgetReceiver").replace(Regex("(?<=[a-z])(?=[A-Z])"), "_").lowercase()
            File(filesDir, "$name${if (night) "-night" else ""}.png").outputStream().use { pen.flatten(Skin(preset.config, snapshot), 100, night, CORNER).compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
        finish()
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
