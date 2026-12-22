package com.schuly.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.ColorFilter
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.color.ColorProvider
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ContentScale
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.schuly.app.MainActivity
import com.schuly.app.R
import es.antonborri.home_widget.actionStartActivity
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** The colours as the app has them: a light and a dark value each, chosen by the system theme. */
class Tok(light: Long, dark: Long) {
    val provider = ColorProvider(day = Color(light), night = Color(dark))
}

object Pal {
    val card = Tok(0xFFFFFFFF, 0xFF111216)
    val muted = Tok(0xFFF1F2F4, 0xFF1C1E24)
    val text = Tok(0xFF111216, 0xFFF1F2F4)
    val sub = Tok(0xFF6B7280, 0xFF9CA1AB)
    val track = Tok(0xFFE4E5E9, 0xFF2A2D35)
    val test = Tok(0xFFDE2024, 0xFFF87171)
    val event = Tok(0xFF8254C4, 0xFFBC98F9)
    val holiday = Tok(0xFFB77610, 0xFFFBBF24)
    val good = Tok(0xFF00884B, 0xFF4ADE80)
    val dim = Tok(0xFFA7ABB3, 0xFF5E636D)
    val bad = Tok(0xFFDE2024, 0xFFF87171)
    val warn = Tok(0xFFB77610, 0xFFFBBF24)
    val ok = Tok(0xFF484848, 0xFFD3D6DC)
    val goodBg = Tok(0xFFD5F9E0, 0xFF12291C)
    val warnBg = Tok(0xFFFFF0C5, 0xFF30260D)
    val badBg = Tok(0xFFFFE5E1, 0xFF351A1C)
    val okBg = Tok(0xFFF1F2F4, 0xFF1C1E24)
    val idTop = Tok(0xFFF7F7F7, 0xFF1D2027)
    val idBottom = Tok(0xFFEAEAEA, 0xFF0E0F13)
    val idCard = Tok(0xFFF7F7F7, 0xFF1D2027)
}

/** The accent of the snapshot as a day/night colour. */
fun accentOf(s: Snapshot): ColorProvider = ColorProvider(day = Color(s.accentLight), night = Color(s.accentDark))

fun load(context: Context): Snapshot = Snapshot.parse(context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).getString(SNAPSHOT_KEY, null)) ?: Snapshot.SIGNED_OUT

/** The tap target: the app on a screen, through home_widget's launch URI. */
fun link(context: Context, path: String): Action = actionStartActivity<MainActivity>(context, Uri.parse("schulywidget://open/$path"))

fun zone(): ZoneId = ZoneId.systemDefault()

object Fmt {
    private fun f(pattern: String) = DateTimeFormatter.ofPattern(pattern, Locale.getDefault())
    private val de get() = Locale.getDefault().language == "de"
    fun hm(ms: Long): String = f("HH:mm").format(java.time.Instant.ofEpochMilli(ms).atZone(zone()))
    fun weekday(d: LocalDate): String = f("EEEE").format(d)
    fun weekdayShort(d: LocalDate): String = f("EEE").format(d).trimEnd('.')

    /** "6 Nov" in English, "6. Nov." in German. */
    fun dayMonth(d: LocalDate): String = if (de) f("d. MMM").format(d).trimEnd('.') + "." else f("d MMM").format(d)

    /** "Fri, 6 Nov" in English, "Fr, 6. Nov." in German. */
    fun dayShortDate(d: LocalDate): String = weekdayShort(d) + ", " + dayMonth(d)
    fun dayLong(d: LocalDate): String = f("EEEE, d. MMMM").format(d)
}

/** "Today", "Tomorrow" or the weekday, for a day the widget shows. */
fun dayName(context: Context, day: LocalDate, today: LocalDate): String = when (day) {
    today -> context.getString(R.string.w_today)
    today.plusDays(1) -> context.getString(R.string.w_tomorrow)
    else -> Fmt.weekday(day)
}

fun daysLeft(context: Context, days: Int): String = when {
    days <= 0 -> context.getString(R.string.w_days_0)
    days == 1 -> context.getString(R.string.w_days_1)
    else -> context.getString(R.string.w_days_n, days)
}

enum class Fit { SMALL, MEDIUM, LARGE }

/** Which layout the room asks for. */
@Composable
fun fit(): Fit {
    val s = LocalSize.current
    return when {
        s.width < 200.dp -> if (s.height >= 200.dp) Fit.LARGE else Fit.SMALL
        s.height < 200.dp -> Fit.MEDIUM
        else -> Fit.LARGE
    }
}

@Composable
fun T(text: String, size: Int, color: ColorProvider, weight: FontWeight = FontWeight.Normal, lines: Int = 1, modifier: GlanceModifier = GlanceModifier) =
    Text(text, modifier, style = TextStyle(color = color, fontSize = size.sp, fontWeight = weight), maxLines = lines)

/** A [Layers] picture at its own size; each layer is tinted with its day/night colour, so a theme switch recolours it at once. */
@Composable
fun Pic(layers: Layers, accent: ColorProvider, modifier: GlanceModifier = GlanceModifier, describe: String? = null) {
    Box(modifier.width(layers.wDp.dp).height(layers.hDp.dp)) {
        for ((key, bitmap) in layers.entries()) {
            Image(ImageProvider(bitmap), describe, GlanceModifier.fillMaxSize(), ContentScale.FillBounds, colorFilter = ColorFilter.tint(if (key === Layers.ACCENT) accent else (key as Tok).provider))
        }
    }
}

/** The widget's surface: the card colour, round, tapping anywhere leads to [tap]. */
@Composable
fun Frame(tap: Action, padding: Int = 14, bg: Tok = Pal.card, content: @Composable () -> Unit) {
    Box(GlanceModifier.fillMaxSize().background(bg.provider).cornerRadius(24.dp).clickable(tap).padding(padding.dp), content = { content() })
}

/** The calm state of every widget when nobody is signed in. */
@Composable
fun OpenSchuly(context: Context, snapshot: Snapshot) {
    Frame(link(context, "home")) {
        Column(GlanceModifier.fillMaxSize(), verticalAlignment = Alignment.Vertical.CenterVertically) {
            T("Schuly", 20, Pal.text.provider, FontWeight.Bold)
            Spacer(GlanceModifier.height(2.dp))
            T(context.getString(R.string.w_open_schuly), 13, accentOf(snapshot), FontWeight.Medium, 2)
        }
    }
}

@Composable
fun Dot(color: ColorProvider, size: Int = 8) = Box(GlanceModifier.width(size.dp).height(size.dp).background(color).cornerRadius((size / 2).dp)) {}

@Composable
fun HSpace(w: Int) = Spacer(GlanceModifier.width(w.dp))

@Composable
fun VSpace(h: Int) = Spacer(GlanceModifier.height(h.dp))

@Composable
fun FullRow(modifier: GlanceModifier = GlanceModifier, vertical: Alignment.Vertical = Alignment.Vertical.CenterVertically, content: @Composable () -> Unit) = Row(modifier.fillMaxWidth(), verticalAlignment = vertical, content = { content() })

@Composable
fun localContext(): Context = LocalContext.current

/** Where a long compound may break: before these tails, never in the middle of a part. */
private val TAILS = listOf("ferien", "woche", "tag", "prüfung", "stunde", "unterricht", "test", "arbeit", "lektion", "break", "holidays", "week", "exam", "lesson")

/** A title made to fit: its text, with a hyphen where a compound had to be broken, the size in sp and the lines it may take. */
data class Fitted(val text: String, val sp: Int, val lines: Int)

/** Lays [title] out in [widthDp]: whole words at the largest size from [maxSp] down to [minSp], else long compounds broken before a known tail, else one line that ends in an ellipsis. */
fun fitTitle(context: Context, title: String, widthDp: Float, maxSp: Int, minSp: Int, bold: Boolean = true): Fitted {
    val scale = context.resources.configuration.fontScale
    val paint = android.graphics.Paint().apply { typeface = android.graphics.Typeface.create("sans-serif-medium", if (bold) android.graphics.Typeface.BOLD else android.graphics.Typeface.NORMAL) }
    fun width(text: String, sp: Int): Float { paint.textSize = sp * scale; return paint.measureText(text) }
    fun size(words: List<String>, from: Int, to: Int) = (from downTo to).firstOrNull { sp -> words.all { width(it, sp) <= widthDp - 1 } }
    val words = title.split(' ')
    // A slightly smaller title in whole words reads better than a broken one.
    size(words, maxSp, (maxSp * 0.8f).toInt().coerceAtLeast(minSp))?.let { return Fitted(title, it, 2) }
    val parts = words.map(::splitCompound)
    size(parts.flatten(), maxSp, minSp)?.let { sp ->
        return Fitted(words.zip(parts).joinToString(" ") { (word, p) -> if (p.size == 2 && width(word, sp) > widthDp - 1) p[0] + "\n" + p[1] else word }, sp, 2)
    }
    return Fitted(title, minSp, 1)
}

/** "Weihnachtsferien" as "Weihnachts-" and "ferien"; a word without a known tail stays whole. */
fun splitCompound(word: String): List<String> {
    val at = TAILS.map { word.lowercase().lastIndexOf(it) }.filter { it > 2 && word.length > 8 }.maxOrNull() ?: return listOf(word)
    return listOf(word.substring(0, at).trimEnd('-') + "-", word.substring(at))
}
