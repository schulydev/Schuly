import SwiftUI
import WidgetKit

extension GraphicsContext {
    func box(_ r: CGRect, _ radius: CGFloat, _ color: Color) {
        fill(Path(roundedRect: r, cornerRadius: radius, style: .continuous), with: .color(color))
    }

    func disc(_ c: CGPoint, _ r: CGFloat, _ color: Color) {
        fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
    }

    func segment(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: CGFloat) {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// The same drawing turned by `degrees` around `pivot`.
    func turned(_ degrees: Double, around pivot: CGPoint, _ draw: (GraphicsContext) -> Void) {
        var g = self
        g.translateBy(x: pivot.x, y: pivot.y)
        g.rotate(by: .degrees(degrees))
        g.translateBy(x: -pivot.x, y: -pivot.y)
        draw(g)
    }
}

/// A little picture of what an action opens, drawn from the student's own data where there is some. It fills the top of
/// the tile and may run off its edge, so the tile is clipped by whoever places this.
struct ActionArt: View {
    let shortcut: Shortcut
    let theme: Theme
    let c: Ctx
    /// Where the picture sits in the tile.
    let area: CGRect

    var body: some View {
        Canvas { ctx, size in
            switch shortcut {
            case .studentId: studentId(ctx, size)
            case .authenticator: authenticator(ctx)
            case .reportAbsence: reportAbsence(ctx)
            case .timetable: timetable(ctx)
            case .grades: grades(ctx)
            case .absences: absences(ctx)
            case .documents: documents(ctx)
            case .home: home(ctx)
            }
        }
    }

    private var a: CGRect { area }

    /// The card, leaning, its right side out of the picture.
    private func studentId(_ ctx: GraphicsContext, _ size: CGSize) {
        let cw = min(a.width * 1.15, a.height * 1.7)
        let ch = cw / 1.6
        let cx = size.width - cw * 0.92
        let cy = a.minY + (a.height - ch) / 2 + 1
        let card = CGRect(x: cx, y: cy, width: cw, height: ch)
        ctx.turned(-9, around: CGPoint(x: card.midX, y: card.midY)) { g in
            g.box(card, ch * 0.16, theme.page)
            g.stroke(Path(roundedRect: card, cornerRadius: ch * 0.16, style: .continuous), with: .color(theme.secondary.opacity(0.7)), lineWidth: 1.2)
            let ph = ch * 0.5
            g.box(CGRect(x: cx + ch * 0.16, y: cy + ch * 0.18, width: ph * 0.82, height: ph), ph * 0.18, theme.accent)
            g.box(CGRect(x: cx + ch * 0.74, y: cy + ch * 0.24, width: cw * 0.36, height: ch * 0.085), ch * 0.05, theme.text)
            g.box(CGRect(x: cx + ch * 0.74, y: cy + ch * 0.42, width: cw * 0.24, height: ch * 0.07), ch * 0.04, theme.secondary)
            g.box(CGRect(x: cx + ch * 0.16, y: cy + ch * 0.8, width: cw * 0.55, height: ch * 0.06), ch * 0.03, theme.secondary.opacity(0.6))
        }
    }

    /// A code of six, none of it real, and its time running down.
    private func authenticator(_ ctx: GraphicsContext) {
        let r = min(a.height / 2 - 1, a.width * 0.36)
        let center = CGPoint(x: a.width > a.height * 1.4 ? a.minX + r + 2 : a.midX, y: a.midY)
        let ring = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r))
        ctx.stroke(ring, with: .color(theme.text.opacity(0.14)), lineWidth: 3)
        var arc = Path()
        arc.addArc(center: center, radius: r, startAngle: .degrees(-90), endAngle: .degrees(160), clockwise: false)
        ctx.stroke(arc, with: .color(theme.accent), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        let d = r * 0.3
        for row in 0...1 {
            for col in -1...1 { ctx.disc(CGPoint(x: center.x + CGFloat(col) * d * 1.25, y: center.y + (CGFloat(row) - 0.5) * d * 1.5), d * 0.36, theme.text) }
        }
    }

    /// The week, one day crossed out.
    private func reportAbsence(_ ctx: GraphicsContext) {
        let cols = 5
        let rows = a.height > a.width * 0.42 ? 3 : 2
        let gap = min(a.width / CGFloat(cols), a.height / CGFloat(rows))
        let r = gap * 0.3
        let gx = a.minX + r
        let gy = a.minY + (a.height - gap * CGFloat(rows)) / 2 + gap / 2
        for i in 0..<(cols * rows) {
            let p = CGPoint(x: gx + CGFloat(i % cols) * gap, y: gy + CGFloat(i / cols) * gap)
            if i == cols + 2 {
                let q = r * 0.95
                ctx.segment(CGPoint(x: p.x - q, y: p.y - q), CGPoint(x: p.x + q, y: p.y + q), theme.bad, r * 0.62)
                ctx.segment(CGPoint(x: p.x - q, y: p.y + q), CGPoint(x: p.x + q, y: p.y - q), theme.bad, r * 0.62)
            } else {
                ctx.disc(p, r, theme.text.opacity(i < cols + 2 ? 0.35 : 0.14))
            }
        }
    }

    /// The student's own week.
    private func timetable(_ ctx: GraphicsContext) {
        let week = WeekModel.make(agenda: c.snapshot.agenda, now: c.now, calendar: c.cal)
        let n = 5
        let gap: CGFloat = a.width < 80 ? 3 : 4
        let cw = min((a.width - gap * CGFloat(n - 1)) / CGFloat(n), 26)
        let hour = a.height / CGFloat(week.to - week.from)
        let today = c.cal.startOfDay(for: c.now)
        func at(_ d: Date) -> CGFloat {
            let p = c.cal.dateComponents([.hour, .minute], from: d)
            return (CGFloat(p.hour ?? 0) + CGFloat(p.minute ?? 0) / 60 - CGFloat(week.from)) * hour
        }
        let empty = week.blocks.allSatisfy { $0.isEmpty }
        for i in 0..<n {
            let x = a.minX + CGFloat(i) * (cw + gap)
            if empty {
                ctx.box(CGRect(x: x, y: a.minY + a.height * (i % 2 == 0 ? 0.1 : 0.3), width: cw, height: a.height * 0.45), min(3, cw / 2), theme.text.opacity(0.14))
                continue
            }
            guard i < week.blocks.count else { continue }
            let isToday = week.days[i] == today
            for b in week.blocks[i] {
                let h = max(at(b.entry.effectiveEnd) - at(b.entry.start) - 1.5, 2.5)
                let color = b.entry.type == .test ? theme.bad : (isToday ? theme.accent : theme.text.opacity(0.28))
                ctx.box(CGRect(x: x, y: a.minY + at(b.entry.start), width: cw, height: h), min(3, h / 2), color)
            }
        }
    }

    /// A few subjects on the shared grade line.
    private func grades(_ ctx: GraphicsContext) {
        let g = GradesModel(c.snapshot.grades)
        let rows = g.rows.filter { !$0.dots.isEmpty }
        let n = min(rows.count, max(1, min(4, Int(a.height / 13))))
        let x0 = a.minX + 3
        let x1 = a.maxX - 3
        func x(_ pos: Double) -> CGFloat { x0 + (x1 - x0) * CGFloat(pos) }
        guard n > 0 else {
            for i in 0..<2 { ctx.segment(CGPoint(x: x0, y: a.midY + CGFloat(i * 2 - 1) * a.height * 0.2), CGPoint(x: x1, y: a.midY + CGFloat(i * 2 - 1) * a.height * 0.2), theme.text.opacity(0.14), 1.5) }
            return
        }
        let step = a.height / CGFloat(n)
        for (i, row) in rows.prefix(n).enumerated() {
            let y = a.minY + step * (CGFloat(i) + 0.5)
            ctx.segment(CGPoint(x: x0, y: y), CGPoint(x: x1, y: y), theme.text.opacity(0.11), 1.5)
            ctx.segment(CGPoint(x: x0, y: y), CGPoint(x: x(g.scale.fourPosition), y: y), theme.bad.opacity(0.35), 1.5)
            for d in row.dots { ctx.disc(CGPoint(x: x(d.position), y: y), CGFloat(d.radius) * 0.68, theme.tone(d.tone)) }
        }
    }

    /// Days as bars, one of them short.
    private func absences(_ ctx: GraphicsContext) {
        let n = 7
        let gap = a.width / CGFloat(n)
        let bw = min(gap * 0.5, 9)
        let full: [CGFloat] = [1, 1, 0.35, 1, 0.7, 1, 1]
        for i in 0..<n {
            let x = a.minX + CGFloat(i) * gap + (gap - bw) / 2
            let part = full[i] * a.height
            ctx.box(CGRect(x: x, y: a.minY, width: bw, height: a.height), bw / 2, theme.text.opacity(0.11))
            ctx.box(CGRect(x: x, y: a.minY + a.height - part, width: bw, height: part), bw / 2, full[i] < 0.5 ? theme.warn : theme.text.opacity(0.35))
        }
    }

    /// Two sheets, the upper one with a title and lines.
    private func documents(_ ctx: GraphicsContext) {
        let ph = min(a.height * 1.05, a.width * 1.05)
        let pw = ph * 0.74
        let px = a.width > a.height * 1.4 ? a.minX + pw * 0.4 : a.midX - pw / 2
        let py = a.minY + max(0, (a.height - ph) / 2) + 2
        let pivot = CGPoint(x: px + pw / 2, y: py + ph)
        ctx.turned(9, around: pivot) { $0.box(CGRect(x: px, y: py, width: pw, height: ph), 5, theme.text.opacity(0.14)) }
        ctx.turned(-4, around: pivot) { g in
            let sheet = CGRect(x: px, y: py, width: pw, height: ph)
            g.box(sheet, 5, theme.page)
            g.stroke(Path(roundedRect: sheet, cornerRadius: 5, style: .continuous), with: .color(theme.secondary.opacity(0.7)), lineWidth: 1.2)
            g.box(CGRect(x: px + pw * 0.16, y: py + ph * 0.16, width: pw * 0.42, height: ph * 0.075), 2, theme.accent)
            for i in 0...2 {
                g.box(CGRect(x: px + pw * 0.16, y: py + ph * (0.36 + CGFloat(i) * 0.15), width: pw * (i == 2 ? 0.44 : 0.68), height: ph * 0.055), 2, theme.secondary.opacity(0.6))
            }
        }
    }

    private func home(_ ctx: GraphicsContext) {
        let s = min(a.height * 1.05, a.width)
        let x = a.width > a.height * 1.4 ? a.minX : a.midX - s / 2
        let y = a.minY + (a.height - s) / 2
        var roof = Path()
        roof.move(to: CGPoint(x: x, y: y + s * 0.46))
        roof.addLine(to: CGPoint(x: x + s / 2, y: y + s * 0.06))
        roof.addLine(to: CGPoint(x: x + s, y: y + s * 0.46))
        ctx.stroke(roof, with: .color(theme.text), style: StrokeStyle(lineWidth: s * 0.1, lineCap: .round, lineJoin: .round))
        ctx.box(CGRect(x: x + s * 0.14, y: y + s * 0.46, width: s * 0.72, height: s * 0.48), s * 0.08, theme.text)
        ctx.box(CGRect(x: x + s * 0.42, y: y + s * 0.62, width: s * 0.16, height: s * 0.32), s * 0.04, theme.page)
    }
}
