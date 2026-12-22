package com.schuly.app.widgets

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/** What a widget is about; the id is what the settings screen (lib/ui/widgets_config) knows it by. */
enum class Family(val id: String) { TODAY("today"), GRADES("grades"), UPCOMING("upcoming"), STUDENT_ID("studentId"), ACTIONS("actions") }

/** Where an action leads (lib/services/widgets/widget_links.dart). */
enum class Shortcut(val path: String) {
    STUDENT_ID("studentId"), AUTHENTICATOR("authenticator"), REPORT_ABSENCE("reportAbsence"), TIMETABLE("timetable"),
    GRADES("grades"), ABSENCES("absences"), DOCUMENTS("documents"), HOME("home");

    companion object {
        fun of(path: String) = entries.firstOrNull { it.path == path }
    }
}

/** How one placed widget looks and what it shows. Every field is saved, so the settings screen can edit the map as it is. */
data class Config(
    val view: String = "auto",
    /** "system", "light" or "dark". */
    val theme: String = "system",
    /** "card" or "accent". */
    val fill: String = "card",
    /** 0 to 100, the background only. */
    val opacity: Int = 100,
    /** An own accent: its name in the app and its two colours; without one the widget follows the app. */
    val accent: String? = null,
    val accentLight: Int? = null,
    val accentDark: Int? = null,
    val label: Boolean = true,
    val decimals: Int = 1,
    /** The one subject of the subject view. */
    val subject: String? = null,
    /** The subjects of the list; empty for all. */
    val subjects: List<String> = emptyList(),
    val breaks: Boolean = true,
    val room: Boolean = true,
    val teacher: Boolean = true,
    val past: Boolean = true,
    val tests: Boolean = true,
    val events: Boolean = true,
    val holidays: Boolean = true,
    val name: Boolean = true,
    val school: Boolean = true,
    val actions: List<Shortcut> = emptyList(),
    /** A card per action instead of one behind all. */
    val split: Boolean = false,
) {
    fun toJson(): String = JSONObject().apply {
        put("view", view); put("theme", theme); put("fill", fill); put("opacity", opacity)
        put("accent", accent ?: JSONObject.NULL); put("accentLight", accentLight ?: JSONObject.NULL); put("accentDark", accentDark ?: JSONObject.NULL)
        put("label", label); put("decimals", decimals); put("subject", subject ?: JSONObject.NULL); put("subjects", JSONArray(subjects))
        put("breaks", breaks); put("room", room); put("teacher", teacher); put("past", past)
        put("tests", tests); put("events", events); put("holidays", holidays); put("name", name); put("school", school)
        put("actions", JSONArray(actions.map { it.path })); put("split", split)
    }.toString()

    companion object {
        /** Reads what is there over [base], so a config saved by an older build keeps working. */
        fun parse(json: String?, base: Config = Config()): Config {
            val o = try { JSONObject(json ?: return base) } catch (e: Exception) { return base }
            fun str(k: String, or: String?) = if (!o.has(k)) or else if (o.isNull(k)) null else o.optString(k)
            fun int(k: String, or: Int?) = if (!o.has(k)) or else if (o.isNull(k)) null else o.optLong(k).toInt()
            fun list(k: String): List<String>? = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.optString(it) } }
            return Config(
                view = str("view", base.view) ?: base.view,
                theme = str("theme", base.theme) ?: base.theme,
                fill = str("fill", base.fill) ?: base.fill,
                opacity = (int("opacity", base.opacity) ?: base.opacity).coerceIn(0, 100),
                accent = str("accent", base.accent), accentLight = int("accentLight", base.accentLight), accentDark = int("accentDark", base.accentDark),
                label = o.optBoolean("label", base.label),
                decimals = (int("decimals", base.decimals) ?: base.decimals).coerceIn(1, 2),
                subject = str("subject", base.subject), subjects = list("subjects") ?: base.subjects,
                breaks = o.optBoolean("breaks", base.breaks), room = o.optBoolean("room", base.room), teacher = o.optBoolean("teacher", base.teacher), past = o.optBoolean("past", base.past),
                tests = o.optBoolean("tests", base.tests), events = o.optBoolean("events", base.events), holidays = o.optBoolean("holidays", base.holidays),
                name = o.optBoolean("name", base.name), school = o.optBoolean("school", base.school),
                actions = list("actions")?.mapNotNull(Shortcut::of) ?: base.actions, split = o.optBoolean("split", base.split),
            )
        }
    }
}

/** An entry of the launcher's widget list: what it is about, how it starts out, and its size in cells. */
data class Preset(val family: Family, val config: Config, val cols: Int, val rows: Int) {
    /** About what a phone gives that many cells, for a widget whose launcher has not said its size yet. */
    val width get() = cols * 92 - 8
    val height get() = rows * 108 - 8
}

private val ROUND_ACTIONS = listOf(Shortcut.STUDENT_ID, Shortcut.AUTHENTICATOR, Shortcut.REPORT_ABSENCE, Shortcut.TIMETABLE)

val PRESETS: Map<Class<out SchulyReceiver>, Preset> = linkedMapOf(
    TodayWidgetReceiver::class.java to Preset(Family.TODAY, Config(), 4, 3),
    LessonWidgetReceiver::class.java to Preset(Family.TODAY, Config(view = "lesson"), 2, 1),
    GradesWidgetReceiver::class.java to Preset(Family.GRADES, Config(), 4, 2),
    AverageWidgetReceiver::class.java to Preset(Family.GRADES, Config(view = "graph"), 2, 1),
    UpcomingWidgetReceiver::class.java to Preset(Family.UPCOMING, Config(view = "list"), 4, 2),
    CountdownWidgetReceiver::class.java to Preset(Family.UPCOMING, Config(view = "next"), 1, 1),
    StudentIdWidgetReceiver::class.java to Preset(Family.STUDENT_ID, Config(view = "card"), 2, 1),
    ActionWidgetReceiver::class.java to Preset(Family.ACTIONS, Config(view = "art", actions = listOf(Shortcut.AUTHENTICATOR)), 1, 1),
    ActionsWidgetReceiver::class.java to Preset(Family.ACTIONS, Config(view = "round", actions = ROUND_ACTIONS), 4, 1),
)

fun presetOf(className: String?): Preset = PRESETS.entries.firstOrNull { it.key.name == className }?.value ?: PRESETS.values.first()

/** The settings of the placed widgets, by widget id. */
object Configs {
    private fun prefs(context: Context) = context.getSharedPreferences("schuly_widget_config", Context.MODE_PRIVATE)
    fun load(context: Context, id: Int, preset: Preset): Config = Config.parse(prefs(context).getString("$id", null), preset.config)
    fun save(context: Context, id: Int, config: Config) = prefs(context).edit().putString("$id", config.toJson()).apply()
    fun remove(context: Context, ids: IntArray) = prefs(context).edit().apply { ids.forEach { remove("$it") } }.apply()

    /** A restored home screen has new ids for the same widgets. */
    fun move(context: Context, old: IntArray, new: IntArray) {
        val p = prefs(context)
        val kept = old.map { p.getString("$it", null) }
        p.edit().apply { old.forEach { remove("$it") }; new.forEachIndexed { i, id -> kept.getOrNull(i)?.let { putString("$id", it) } } }.apply()
    }
}
