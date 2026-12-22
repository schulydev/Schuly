package com.schuly.app.widgets

import org.json.JSONArray
import org.json.JSONObject

/** The snapshot the app saves (lib/services/widgets/widget_snapshot.dart), as the widgets read it. */
const val SNAPSHOT_VERSION = 1
const val PREFS_NAME = "HomeWidgetPreferences"
const val SNAPSHOT_KEY = "snapshot"

data class Entry(val id: String, val type: String, val title: String, val place: String?, val teacher: String?, val start: Long, val end: Long?, val testName: String? = null) {
    val isHoliday get() = type == "holiday"
    val isEvent get() = type == "event"
    val isTest get() = type == "test"

    /** Lessons and tests fill a slot of the day; an event or a holiday does not. */
    val isSlot get() = type == "lesson" || type == "test"

    /** A lesson without an end lasts 45 minutes, as in the app. */
    val endOrDefault get() = end ?: (start + 45 * 60_000L)
}

data class Dot(val score: Double, val weight: Double)
data class Subject(val name: String, val grade: Double?, val exact: Double?, val counted: Boolean, val dots: List<Dot>)
data class NewGrade(val title: String, val subject: String, val score: Double, val date: Long?)
data class Coming(val type: String, val title: String, val place: String?, val start: Long, val end: Long?)

/** The app's kWidgetAgendaDaysAhead. */
private const val DAYS_AHEAD = 42

data class Snapshot(
    val signedIn: Boolean,
    val accentDark: Int,
    val accentLight: Int,
    val studentName: String?,
    val school: String?,
    val studentIdAvailable: Boolean,
    val absencesAvailable: Boolean,
    val documentsAvailable: Boolean,
    val agenda: List<Entry>,
    val gradeLabel: String?,
    val average: Double?,
    val trend: List<Double>,
    val subjects: List<Subject>,
    val newest: List<NewGrade>,
    val upcoming: List<Coming>,
    val generated: Long = 0,
) {
    /** The saved days have run out: that nothing is found says nothing, only opening the app does. */
    fun ranOut(now: Long) = generated > 0 && now > generated + DAYS_AHEAD * 86_400_000L

    companion object {
        /** What a widget shows without usable data: "Open Schuly". */
        val SIGNED_OUT = Snapshot(false, 0xFF4EA8FF.toInt(), 0xFF0A6FD0.toInt(), null, null, false, false, false, emptyList(), null, null, emptyList(), emptyList(), emptyList(), emptyList())

        /** Null for nothing saved or a version this build does not know, which the widgets treat as signed out. */
        fun parse(json: String?): Snapshot? {
            if (json.isNullOrBlank()) return null
            return try {
                val o = JSONObject(json)
                if (o.optInt("v", 0) != SNAPSHOT_VERSION) return null
                val accent = o.optJSONObject("accent")
                val caps = o.optJSONObject("caps")
                val student = o.optJSONObject("student")
                val grades = o.optJSONObject("grades")
                Snapshot(
                    signedIn = o.optString("state") == "ready",
                    accentDark = color(accent?.optString("dark"), SIGNED_OUT.accentDark),
                    accentLight = color(accent?.optString("light"), SIGNED_OUT.accentLight),
                    studentName = student?.optString("name")?.ifBlank { null },
                    school = student?.optString("school")?.ifBlank { null },
                    studentIdAvailable = caps?.optBoolean("studentId", true) ?: true,
                    absencesAvailable = caps?.optBoolean("absences", true) ?: true,
                    documentsAvailable = caps?.optBoolean("documents", false) ?: false,
                    agenda = list(o.optJSONArray("agenda")) {
                        Entry(it.optString("id"), it.optString("type"), it.optString("title"), it.str("place"), it.str("teacher"), it.getLong("start"), if (it.isNull("end")) null else it.getLong("end"), it.str("testName"))
                    },
                    gradeLabel = grades?.str("label"),
                    average = grades?.dbl("average"),
                    trend = doubles(grades?.optJSONArray("trend")),
                    subjects = list(grades?.optJSONArray("subjects")) { s ->
                        Subject(s.optString("name"), s.dbl("grade"), s.dbl("exact"), s.optBoolean("counted", true), list(s.optJSONArray("dots")) { Dot(it.getDouble("s"), it.optDouble("w", 1.0)) })
                    },
                    newest = list(grades?.optJSONArray("newest")) { NewGrade(it.optString("title"), it.optString("subject"), it.getDouble("score"), if (it.isNull("date")) null else it.getLong("date")) },
                    upcoming = list(o.optJSONArray("upcoming")) { Coming(it.optString("type"), it.optString("title"), it.str("place"), it.getLong("start"), if (it.isNull("end")) null else it.getLong("end")) },
                    generated = o.optLong("generated", 0),
                )
            } catch (e: Exception) {
                null
            }
        }

        private fun color(hex: String?, fallback: Int): Int {
            val v = hex?.removePrefix("#")?.toLongOrNull(16) ?: return fallback
            return (0xFF000000L or v).toInt()
        }

        private fun JSONObject.str(key: String): String? = if (isNull(key)) null else optString(key).ifBlank { null }
        private fun JSONObject.dbl(key: String): Double? = if (isNull(key) || !has(key)) null else optDouble(key)

        private fun <T> list(a: JSONArray?, map: (JSONObject) -> T): List<T> = if (a == null) emptyList() else (0 until a.length()).map { map(a.getJSONObject(it)) }

        private fun doubles(a: JSONArray?): List<Double> = if (a == null) emptyList() else (0 until a.length()).map { a.getDouble(it) }
    }
}
