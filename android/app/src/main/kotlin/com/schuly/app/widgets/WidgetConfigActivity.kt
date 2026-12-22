package com.schuly.app.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import org.json.JSONArray
import org.json.JSONObject

/**
 * The settings of one widget: the Flutter screen in lib/ui/widgets_config over the wallpaper. It opens when a widget is placed and from
 * the launcher's own "settings" on it. The widget itself is always drawn here, so what the screen shows is what gets placed.
 */
class WidgetConfigActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val widgetId by lazy { intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID) ?: AppWidgetManager.INVALID_APPWIDGET_ID }

    override fun getDartEntrypointFunctionName() = "widgetConfigMain"
    override fun getBackgroundMode() = BackgroundMode.transparent

    // The screen takes no links and restores nothing of the app's.
    override fun shouldHandleDeeplinking() = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Leaving without saving takes a widget that is being placed off again.
        setResult(Activity.RESULT_CANCELED, result())
        if (AppWidgetManager.getInstance(this).getAppWidgetInfo(widgetId) == null) finish()
    }

    private fun result() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val manager = AppWidgetManager.getInstance(this)
        val preset = presetOf(manager.getAppWidgetInfo(widgetId)?.provider?.className)
        val snapshot = load(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.schuly.app/widget_config").setMethodCallHandler { call, reply ->
            when (call.method) {
                "load" -> {
                    val size = Render.sizes(manager.getAppWidgetOptions(widgetId), preset).first()
                    reply.success(
                        JSONObject().apply {
                            put("family", preset.family.id)
                            put("width", size.width.toDouble()); put("height", size.height.toDouble())
                            put("signedIn", snapshot.signedIn)
                            put("config", JSONObject(Configs.load(this@WidgetConfigActivity, widgetId, preset).toJson()))
                            put("subjects", JSONArray(snapshot.subjects.map { it.name }))
                            put("actions", JSONArray((if (snapshot.signedIn) availableShortcuts(snapshot) else Shortcut.entries).map { it.path }))
                        }.toString(),
                    )
                }
                "render" -> {
                    val config = Config.parse(call.argument("config"), preset.config)
                    val w = call.argument<Double>("width")!!.toFloat(); val h = call.argument<Double>("height")!!.toFloat()
                    val night = call.argument<Boolean>("night")!!
                    val shrink = call.argument<Double>("scale")!!.toFloat()
                    worker.execute {
                        val picture = runCatching {
                            // A thumbnail is the same drawing with fewer pixels.
                            val most = if (shrink < 1) w * h * resources.displayMetrics.density.let { it * it } * shrink * shrink else Float.MAX_VALUE
                            val bitmap = Render.draw(this, preset.family, config, snapshot, w, h, most = most).first.flatten(Skin(config, snapshot), config.opacity, night, CORNER / Render.zoom(this, w, h))
                            val bytes = ByteBuffer.allocate(bitmap.byteCount).also(bitmap::copyPixelsToBuffer).array()
                            mapOf("width" to bitmap.width, "height" to bitmap.height, "pixels" to bytes)
                        }
                        main.post { picture.fold(reply::success) { reply.error("render", it.toString(), null) } }
                    }
                }
                "save" -> {
                    Configs.save(this, widgetId, Config.parse(call.argument("config"), preset.config))
                    val context: Context = applicationContext
                    worker.execute {
                        Render.update(context, intArrayOf(widgetId))
                        schedule(context)
                        main.post { setResult(Activity.RESULT_OK, result()); reply.success(null); finish() }
                    }
                }
                "cancel" -> { reply.success(null); finish() }
                else -> reply.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }
}
