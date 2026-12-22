package com.schuly.app.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.glance.appwidget.GlanceAppWidgetManager
import com.schuly.app.R
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/** Asks which action the small quick-actions widget stands for. Drawn by hand to look like the app's sheets. */
class ActionsConfigActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        appWidgetId = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return finish()

        val snapshot = load(this)
        val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        val ink = Ink(night, if (night) snapshot.accentDark else snapshot.accentLight)
        val page = if (night) 0xFF07080A.toInt() else 0xFFF6F6F7.toInt()
        val card = if (night) 0xFF111216.toInt() else Color.WHITE
        val d = resources.displayMetrics.density
        fun px(v: Int) = (v * d).toInt()

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(page)
            setPadding(px(20), px(56), px(20), px(20))
        }
        root.addView(TextView(this).apply {
            text = getString(R.string.w_actions_label)
            setTextColor(ink.text)
            textSize = 26f
            typeface = Charts.geist(this@ActionsConfigActivity, "SemiBold")
            setPadding(px(4), 0, 0, px(18))
        })
        val current = savedAction(this, appWidgetId)
        for (which in availableShortcuts(snapshot)) {
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(px(16), px(14), px(16), px(14))
                background = GradientDrawable().apply {
                    setColor(card)
                    cornerRadius = px(18).toFloat()
                    setStroke(px(1), if (which == current) ink.accent else if (night) 0x14FFFFFF else 0xFFE5E5E5.toInt())
                }
                isClickable = true
                setOnClickListener { choose(which) }
            }
            row.addView(ImageView(this).apply { setImageBitmap(Glyphs.bitmap(this@ActionsConfigActivity, which, 24f, ink.text)) })
            row.addView(TextView(this).apply {
                text = shortcutName(this@ActionsConfigActivity, which)
                setTextColor(ink.text)
                textSize = 16f
                typeface = Typeface.create(Charts.geist(this@ActionsConfigActivity, "Medium"), Typeface.NORMAL)
                setPadding(px(14), 0, 0, 0)
            })
            root.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = px(10) })
        }
        setContentView(root)
        window.statusBarColor = page
        window.navigationBarColor = page
        if (!night && android.os.Build.VERSION.SDK_INT >= 23) window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
    }

    private fun choose(which: Shortcut) {
        saveAction(this, appWidgetId, which)
        CoroutineScope(Dispatchers.Main).launch {
            ActionsWidget().update(this@ActionsConfigActivity, GlanceAppWidgetManager(this@ActionsConfigActivity).getGlanceIdBy(appWidgetId))
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))
            finish()
        }
    }
}
