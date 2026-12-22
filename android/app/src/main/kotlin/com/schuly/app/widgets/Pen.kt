package com.schuly.app.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.min

/**
 * The colours a widget is drawn with, as the app has them: a light and a dark value each. They stack in this order, so fills come
 * before lines and words come last. [onAccent] is how strong the colour is on a widget filled with the accent, where everything is
 * drawn in the one colour that reads there.
 */
enum class Tok(val light: Long, val dark: Long, val onAccent: Float) {
    CARD(0xFFFFFFFF, 0xFF111216, 0f),
    ID_TOP(0xFFF7F7F7, 0xFF1D2027, 0f),
    ID_BOTTOM(0xFFEAEAEA, 0xFF0E0F13, 0f),
    MUTED(0xFFF1F2F4, 0xFF1C1E24, 0.14f),
    GOOD_BG(0xFFD5F9E0, 0xFF12291C, 0.18f),
    WARN_BG(0xFFFFF0C5, 0xFF30260D, 0.18f),
    BAD_BG(0xFFFFE5E1, 0xFF351A1C, 0.18f),
    LINE(0xFFDCDEE3, 0xFF2E3139, 0.28f),
    GLOW(0, 0, 0f),
    DIM(0xFFA7ABB3, 0xFF5E636D, 0.5f),
    SUB(0xFF6B7280, 0xFF9CA1AB, 0.76f),
    TICK(0xFF111216, 0xFFF1F2F4, 1f),
    OK(0xFF484848, 0xFFD3D6DC, 1f),
    GOOD(0xFF00884B, 0xFF4ADE80, 1f),
    WARN(0xFFB77610, 0xFFFBBF24, 1f),
    BAD(0xFFDE2024, 0xFFF87171, 1f),
    EVENT(0xFF8254C4, 0xFFBC98F9, 1f),
    ACCENT(0, 0, 1f),
    TEXT(0xFF111216, 0xFFF1F2F4, 1f),
}

fun fg(t: Tone) = when (t) { Tone.GOOD -> Tok.GOOD; Tone.WARN -> Tok.WARN; Tone.BAD -> Tok.BAD; Tone.OK -> Tok.OK }
fun bg(t: Tone) = when (t) { Tone.GOOD -> Tok.GOOD_BG; Tone.WARN -> Tok.WARN_BG; Tone.BAD -> Tok.BAD_BG; Tone.OK -> Tok.MUTED }

/** Turns the tokens into colours for one widget: its theme, its accent and its fill. */
class Skin(private val config: Config, private val snapshot: Snapshot) {
    private fun accent(night: Boolean) = if (night) config.accentDark ?: snapshot.accentDark else config.accentLight ?: snapshot.accentLight

    /** The colour on a light or a dark system; a widget with a fixed theme gives the same for both. */
    fun color(tok: Tok, systemNight: Boolean): Int {
        val night = when (config.theme) { "light" -> false; "dark" -> true; else -> systemNight }
        val accent = accent(night)
        if (config.fill != "accent") return if (tok == Tok.ACCENT || tok == Tok.GLOW) accent else (if (night) tok.dark else tok.light).toInt()
        if (tok == Tok.CARD || tok == Tok.ID_TOP) return accent
        val on = if (readsBetterDark(accent)) 0xFF07080A.toInt() else Color.WHITE
        if (tok == Tok.ID_BOTTOM) return mix(accent, Color.BLACK, 0.18f)
        return Color.argb((tok.onAccent * 255).toInt(), Color.red(on), Color.green(on), Color.blue(on))
    }

    private fun readsBetterDark(c: Int): Boolean {
        fun lin(v: Int) = (v / 255.0).let { if (it <= 0.03928) it / 12.92 else Math.pow((it + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(Color.red(c)) + 0.7152 * lin(Color.green(c)) + 0.0722 * lin(Color.blue(c)) > 0.2
    }

    private fun mix(a: Int, b: Int, t: Float) = Color.rgb((Color.red(a) + (Color.red(b) - Color.red(a)) * t).toInt(), (Color.green(a) + (Color.green(b) - Color.green(a)) * t).toInt(), (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * t).toInt())
}

object Geist {
    private val faces = HashMap<String, Typeface>()

    /** Geist from the Flutter assets; the system font when the file is not there. */
    @Synchronized
    fun of(context: Context, weight: String): Typeface = faces.getOrPut(weight) {
        try {
            Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Geist-$weight.ttf")
        } catch (e: Exception) {
            Typeface.DEFAULT
        }
    }
}

/** Font weights by the name of their file. */
const val REGULAR = "Regular"
const val MEDIUM = "Medium"
const val SEMI = "SemiBold"

/** A title made to fit: its lines and its size. */
data class Fitted(val lines: List<String>, val size: Float) {
    val lineHeight get() = size * 1.16f
    val height get() = lines.size * lineHeight
}

/**
 * Draws a widget [w] by [h] dp large into one mask per colour. A mask is tinted when it is shown, so the system recolours the widget the
 * moment the theme switches. All measures are in dp, [px] is how many pixels one of them has.
 */
class Pen(val context: Context, val w: Float, val h: Float, private val px: Float) {
    private class Sheet(val bitmap: Bitmap, val canvas: Canvas)

    private val sheets = sortedMapOf<Tok, Sheet>()
    private var clip: Path? = null
    private var turn: Triple<Float, Float, Float>? = null

    /** The rows of tap targets, top to bottom, when the widget has more than one. */
    var taps: List<List<String>> = emptyList()

    /** What a screen reader says. */
    val spoken = LinkedHashSet<String>()

    /** The widget's own corner, for what is drawn along its edge. */
    var corner = CORNER

    /** False when the widget draws its cards itself. */
    var card = true

    private inline fun on(tok: Tok, draw: (Canvas) -> Unit) {
        val c = sheets.getOrPut(tok) { Bitmap.createBitmap(max(1, (w * px).toInt()), max(1, (h * px).toInt()), Bitmap.Config.ALPHA_8).let { Sheet(it, Canvas(it).apply { scale(px, px) }) } }.canvas
        c.save()
        clip?.let(c::clipPath)
        turn?.let { (deg, x, y) -> c.rotate(deg, x, y) }
        draw(c)
        c.restore()
    }

    /** Draws only inside a rounded rectangle. */
    fun clipped(x: Float, y: Float, w: Float, h: Float, r: Float, draw: () -> Unit) {
        val before = clip
        clip = Path().apply { addRoundRect(RectF(x, y, x + w, y + h), r, r, Path.Direction.CW) }
        draw()
        clip = before
    }

    fun turned(degrees: Float, x: Float, y: Float, draw: () -> Unit) {
        turn = Triple(degrees, x, y)
        draw()
        turn = null
    }

    private fun paint(alpha: Float = 1f) = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb((alpha * 255).toInt(), 255, 255, 255) }
    private fun stroke(width: Float, alpha: Float, round: Boolean = true) = paint(alpha).apply { style = Paint.Style.STROKE; strokeWidth = width; if (round) { strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND } }

    private val texts = HashMap<String, Paint>()
    private fun type(size: Float, face: String) = texts.getOrPut("$face$size") {
        Paint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
            typeface = Geist.of(context, face); textSize = size
            letterSpacing = if (size >= 30) -0.045f else if (size >= 15) -0.02f else 0f
        }
    }

    fun measure(text: String, size: Float, face: String = REGULAR): Float = type(size, face).measureText(text)

    /** [text] cut to [width] with an ellipsis. */
    fun cut(text: String, width: Float, size: Float, face: String = REGULAR): String {
        if (measure(text, size, face) <= width) return text
        var s = text
        while (s.isNotEmpty() && measure("$s…", size, face) > width) s = s.dropLast(1)
        return s.trimEnd(' ', '-', ',', '–') + "…"
    }

    /** One line of text on the baseline [y]; returns its width. [align] is 0 for left, 0.5 for centred on [x], 1 for right. */
    fun text(text: String, x: Float, y: Float, size: Float, tok: Tok = Tok.TEXT, face: String = REGULAR, width: Float = Float.MAX_VALUE, align: Float = 0f, alpha: Float = 1f): Float {
        val s = cut(text, width, size, face)
        val p = type(size, face)
        val wide = p.measureText(s)
        p.color = Color.argb((alpha * 255).toInt(), 255, 255, 255)
        on(tok) { it.drawText(s, x - wide * align, y, p) }
        if (text.isNotBlank()) spoken += text
        return wide
    }

    /** The size from [from] down to [to] at which [text] fits on one line of [width]. */
    fun shrink(text: String, width: Float, from: Float, to: Float, face: String = REGULAR) = min(from, max(to, from * width / measure(text, from, face)))

    fun lines(f: Fitted, x: Float, top: Float, tok: Tok = Tok.TEXT, face: String = SEMI, width: Float = Float.MAX_VALUE, align: Float = 0f) =
        f.lines.forEachIndexed { i, s -> text(s, x, top + f.size * 0.92f + i * f.lineHeight, f.size, tok, face, width, align) }

    /**
     * Lays [title] out in at most [lines] lines of [width]: the largest size from [from] down to [to] at which every word fits. A long
     * compound is broken before a known tail; if nothing helps, the last line ends in an ellipsis.
     */
    fun fit(title: String, width: Float, height: Float, from: Float, to: Float, lines: Int = 2, face: String = SEMI): Fitted {
        fun wrap(words: List<String>, size: Float): List<String>? {
            val out = ArrayList<String>()
            for (word in words) {
                if (measure(word.removeSuffix(BREAK).removeSuffix(GLUE), size, face) > width) return null
                val last = out.lastOrNull()
                // A compound broken in two puts its tail on the next line; the hyphen says they belong together.
                // The parts of a hyphenated name may stay together.
                val joined = if (last == null) word else if (last.endsWith(BREAK)) null else if (last.endsWith(GLUE)) last.removeSuffix(GLUE) + word else "$last $word"
                if (joined != null && measure(joined.removeSuffix(BREAK).removeSuffix(GLUE), size, face) <= width) { if (last == null) out += joined else out[out.size - 1] = joined } else out += word
            }
            return if (out.size <= lines && out.size * size * 1.16f <= height + 0.5f) out.map { it.replace(BREAK, "").replace(GLUE, "") } else null
        }
        val whole = title.trim().split(Regex("\\s+"))
        val words = whole.flatMap { w -> w.split(Regex("(?<=\\p{L}-)(?=\\p{L})")).let { parts -> parts.mapIndexed { i, s -> if (i < parts.size - 1) s + GLUE else s } } }
        // Whole words first: a slightly smaller title reads better than a broken one.
        var size = from
        while (size >= max(to, from * 0.8f)) { wrap(whole, size)?.let { return Fitted(it, size) }; size -= 0.5f }
        val parts = words.flatMap { w -> splitCompound(w).let { if (it.size == 2) listOf(it[0] + BREAK, it[1]) else it } }
        size = from
        while (size >= to) { wrap(words, size)?.let { return Fitted(it, size) }; wrap(parts, size)?.let { return Fitted(it, size) }; size -= 0.5f }
        val room = min(lines, max(1, (height / (to * 1.16f)).toInt()))
        val out = ArrayList<String>()
        var rest = whole
        while (rest.isNotEmpty() && out.size < room) {
            var n = 0
            while (n < rest.size && measure(rest.take(n + 1).joinToString(" "), to, face) <= width) n++
            if (out.size == room - 1 || n == 0) { out += cut(rest.joinToString(" "), width, to, face); break }
            out += rest.take(n).joinToString(" ")
            rest = rest.drop(n)
        }
        return Fitted(out, to)
    }

    fun box(tok: Tok, x: Float, y: Float, w: Float, h: Float, r: Float, alpha: Float = 1f) = on(tok) { it.drawRoundRect(RectF(x, y, x + w, y + h), r, r, paint(alpha)) }
    fun outline(tok: Tok, x: Float, y: Float, w: Float, h: Float, r: Float, width: Float = 1f, alpha: Float = 1f) = on(tok) { it.drawRoundRect(RectF(x, y, x + w, y + h), r, r, stroke(width, alpha)) }
    fun line(tok: Tok, x0: Float, y0: Float, x1: Float, y1: Float, width: Float = 1.5f, alpha: Float = 1f, round: Boolean = true) = on(tok) { it.drawLine(x0, y0, x1, y1, stroke(width, alpha, round)) }
    fun dashed(tok: Tok, x0: Float, y0: Float, x1: Float, y1: Float, alpha: Float = 1f) = on(tok) { it.drawLine(x0, y0, x1, y1, stroke(1f, alpha, false).apply { pathEffect = android.graphics.DashPathEffect(floatArrayOf(3f, 4f), 0f) }) }
    fun dot(tok: Tok, x: Float, y: Float, r: Float, alpha: Float = 1f) = on(tok) { it.drawCircle(x, y, r, paint(alpha)) }
    fun ring(tok: Tok, x: Float, y: Float, r: Float, width: Float = 1.6f, alpha: Float = 1f) = on(tok) { it.drawCircle(x, y, r, stroke(width, alpha)) }
    fun arc(tok: Tok, x: Float, y: Float, r: Float, from: Float, sweep: Float, width: Float) = on(tok) { it.drawArc(RectF(x - r, y - r, x + r, y + r), from, sweep, false, stroke(width, 1f)) }
    fun shape(tok: Tok, path: Path, alpha: Float = 1f) = on(tok) { it.drawPath(path, paint(alpha)) }
    fun trace(tok: Tok, path: Path, width: Float, alpha: Float = 1f) = on(tok) { it.drawPath(path, stroke(width, alpha)) }

    /** [path] filled so that it fades out from [top] to [bottom]. */
    fun fade(tok: Tok, path: Path, top: Float, bottom: Float, alpha: Float) = on(tok) { it.drawPath(path, paint().apply { shader = LinearGradient(0f, top, 0f, bottom, Color.argb((alpha * 255).toInt(), 255, 255, 255), 0x00FFFFFF, Shader.TileMode.CLAMP) }) }
    fun slope(tok: Tok, x: Float, y: Float, w: Float, h: Float) = on(tok) { it.drawRect(x, y, x + w, y + h, paint().apply { shader = LinearGradient(x, y, x + w, y + h, 0x00FFFFFF, -1, Shader.TileMode.CLAMP) }) }
    fun glow(tok: Tok, x: Float, y: Float, r: Float, alpha: Float) = on(tok) { it.drawCircle(x, y, r, paint().apply { shader = RadialGradient(x, y, r, Color.argb((alpha * 255).toInt(), 255, 255, 255), 0x00FFFFFF, Shader.TileMode.CLAMP) }) }
    fun stamp(tok: Tok, mask: Bitmap, x: Float, y: Float, w: Float, h: Float) = on(tok) { it.drawBitmap(mask, null, RectF(x, y, x + w, y + h), Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)) }

    /** Takes a rectangle or a circle out of what is already drawn in [toks], so a line does not run through a word or a dot. */
    fun erase(x: Float, y: Float, w: Float, h: Float, vararg toks: Tok) = toks.forEach { if (it in sheets) on(it) { c -> c.drawRect(x, y, x + w, y + h, CLEAR) } }
    fun eraseDot(x: Float, y: Float, r: Float, vararg toks: Tok) = toks.forEach { if (it in sheets) on(it) { c -> c.drawCircle(x, y, r, CLEAR) } }

    /** A mask, cut to what is on it, and where it goes in pixels. */
    class Mask(val tok: Tok, val bitmap: Bitmap, val left: Int, val top: Int)

    val pixelWidth get() = max(1, (w * px).toInt())
    val pixelHeight get() = max(1, (h * px).toInt())

    fun masks(): List<Mask> = sheets.mapNotNull { (tok, s) ->
        val r = inked(s.bitmap) ?: return@mapNotNull null
        Mask(tok, Bitmap.createBitmap(s.bitmap, r.left, r.top, r.width(), r.height()), r.left, r.top)
    }

    private fun inked(b: Bitmap): Rect? {
        val stride = b.rowBytes
        val bytes = ByteBuffer.allocate(stride * b.height).also(b::copyPixelsToBuffer).array()
        var left = b.width; var right = -1; var top = -1; var bottom = -1
        for (y in 0 until b.height) {
            val row = y * stride
            var l = 0
            while (l < b.width && bytes[row + l].toInt() == 0) l++
            if (l == b.width) continue
            var r = b.width - 1
            while (bytes[row + r].toInt() == 0) r--
            if (top < 0) top = y
            bottom = y; left = min(left, l); right = max(right, r)
        }
        return if (right < 0) null else Rect(left, top, right + 1, bottom + 1)
    }

    /** The widget as one picture, for the settings screen and the previews in the launcher's list. */
    fun flatten(skin: Skin, opacity: Int, night: Boolean, radius: Float): Bitmap {
        val out = Bitmap.createBitmap(pixelWidth, pixelHeight, Bitmap.Config.ARGB_8888)
        val c = Canvas(out)
        val shape = Path().apply { addRoundRect(RectF(0f, 0f, out.width.toFloat(), out.height.toFloat()), radius * px, radius * px, Path.Direction.CW) }
        if (card) c.drawPath(shape, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = skin.color(Tok.CARD, night); alpha = opacity * 255 / 100 })
        for (m in masks()) {
            val color = skin.color(m.tok, night)
            val p = Paint().apply { colorFilter = PorterDuffColorFilter(color, PorterDuff.Mode.SRC_IN); if (m.tok == Tok.CARD) alpha = opacity * 255 / 100 }
            c.drawBitmap(m.bitmap, m.left.toFloat(), m.top.toFloat(), p)
        }
        return out
    }

    private companion object {
        const val BREAK = "\u200B"
        const val GLUE = "\u200C"
        val CLEAR = Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR) }
    }
}
