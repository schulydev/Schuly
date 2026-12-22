package com.schuly.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
    fun hm(ms: Long): String = f("HH:mm").format(java.time.Instant.ofEpochMilli(ms).atZone(zone()))
    fun weekday(d: LocalDate): String = f("EEEE").format(d)
    fun weekdayShort(d: LocalDate): String = f("EEE").format(d).trimEnd('.')
    fun dayMonth(d: LocalDate): String = f("d. MMM").format(d)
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

@Composable
fun Img(bitmap: Bitmap, modifier: GlanceModifier = GlanceModifier) = Image(ImageProvider(bitmap), null, modifier, ContentScale.Fit)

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

/** The largest size, up to [maxSp], at which the longest word of [text] still fits [widthDp]; a word is never broken in the middle. */
fun fitSize(text: String, widthDp: Float, maxSp: Int, minSp: Int = 11): Int {
    val longest = text.split(' ', '-', '/').maxOfOrNull { it.length } ?: 1
    return (widthDp / (longest.coerceAtLeast(1) * 0.6f)).toInt().coerceIn(minSp, maxSp)
}
