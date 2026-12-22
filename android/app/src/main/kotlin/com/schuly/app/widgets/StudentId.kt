package com.schuly.app.widgets

import com.schuly.app.R
import kotlin.math.min

private fun Scene.schoolYear(): String {
    val start = if (today.monthValue >= 8) today.year else today.year - 1
    return "$start/${((start + 1) % 100).toString().padStart(2, '0')}"
}

/** One tap to the student ID in the app, drawn as its card. The QR code and the photo never reach the home screen. */
fun paintStudentId(p: Pen, s: Scene): String {
    val pad = p.pad
    val name = s.snapshot.studentName?.takeIf { s.config.name }
    val school = s.snapshot.school?.takeIf { s.config.school }
    val label = s.s(R.string.w_student_id)
    if (s.config.view == "plain") {
        val size = min(min(p.w, p.h) - 2 * pad, 40f)
        if (p.room == Room.BAR) {
            glyph(p, Shortcut.STUDENT_ID, pad + size / 2, p.h / 2, size * 0.8f, Tok.TEXT)
            val x = pad + size + 8
            val t = p.fit(name ?: label, p.w - pad - x, p.h - 2 * pad - 14, 16f, 11f)
            val sub = if (name == null) school else label
            val top = (p.h - t.height - (if (sub == null) 0 else 15)) / 2
            p.lines(t, x, top)
            sub?.let { p.text(it, x, top + t.height + 11, 12f, Tok.SUB, width = p.w - pad - x) }
        } else {
            glyph(p, Shortcut.STUDENT_ID, pad + size * 0.4f, pad + size * 0.4f, size * 0.8f, Tok.TEXT)
            val t = p.fit(name ?: label, p.w - 2 * pad, p.h - 2 * pad - size, if (p.w < ONE_WIDE) 13.5f else 20f, 10f)
            p.lines(t, pad, p.h - pad - t.height + 2)
        }
        return "studentId"
    }
    // The card's face: its gradient, the accent's light in the corner, and the hairline.
    p.box(Tok.ID_TOP, 0f, 0f, p.w, p.h, p.corner)
    p.slope(Tok.ID_BOTTOM, 0f, 0f, p.w, p.h)
    p.glow(Tok.GLOW, p.w - p.w * 0.12f, p.h * 0.1f, min(p.w, 260f) * 0.75f, 0.22f)
    p.outline(Tok.LINE, 0.6f, 0.6f, p.w - 1.2f, p.h - 1.2f, p.corner - 0.6f, 1.2f)
    // A tall card has room for the mark.
    if (p.h >= 170) p.stamp(Tok.LINE, logo(s.context), pad - 4, pad + 24, 56f, 56f)
    val width = p.w - 2 * pad
    val year = s.schoolYear()
    val small = p.w < ONE_WIDE
    val short = if (p.measure(label, 9f, MEDIUM) > width) s.s(R.string.w_action_id) else label
    p.text(short, pad, pad + 9, p.shrink(short, width - 1, if (small) 10.5f else 12f, 8.5f, MEDIUM), Tok.SUB, MEDIUM, width)
    if (!small && p.measure(label, 12f, MEDIUM) + p.measure(year, 12f, MEDIUM) + 12 < width) p.text(year, p.w - pad, pad + 9, 12f, Tok.SUB, MEDIUM, align = 1f)
    val foot = if (school != null && !small && p.h >= 84) 16f else 0f
    if (foot > 0) p.text(school!!, pad, p.h - pad, 12f, Tok.SUB, width = width)
    if (name != null) {
        val from = if (small) 15f else if (p.w >= 260 && p.h >= ONE_HIGH) 26f else 19f
        val t = p.fit(name, width, p.h - 2 * pad - 14 - foot, from, 11f, if (p.h >= 100 && small || p.h >= 170) 2 else 1)
        p.lines(t, pad, p.h - pad - foot - t.height + 3)
    } else if (foot == 0f) glyph(p, Shortcut.STUDENT_ID, p.w - pad - 14, p.h - pad - 14, 28f, Tok.TEXT)
    return "studentId"
}
