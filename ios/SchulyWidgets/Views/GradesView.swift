import SwiftUI
import WidgetKit

struct GradesView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        if c.snapshot.isReady {
            let g = GradesModel(c.snapshot.grades)
            Themed(c.snapshot.accent) { t in
                if !g.hasGrades {
                    empty(c, t)
                } else {
                    switch c.options.view {
                    case "average": averageOnly(c, g, t)
                    case "graph": averageGraph(c, g, t)
                    case "newest": newest(c, g, t)
                    case "subjects": subjects(c, g, t)
                    case "subject": oneSubject(c, g, t)
                    default: automatic(c, g, t)
                    }
                }
            }
            .pageBackground(c.snapshot.accent)
            .widgetURL(DeepLink.grades)
        } else {
            OpenSchulyView(snapshot: c.snapshot)
        }
    }

    private func empty(_ c: Ctx, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(c.str.get("semesterAverage")).font(geist(12, .medium)).foregroundColor(t.secondary)
            Spacer(minLength: 0)
            Text(c.str.get("noGrades")).tight(20).foregroundColor(t.text)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func average(_ c: Ctx, _ g: GradesModel, _ t: Theme, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if c.options.label { Text(c.str.get("semesterAverage")).font(geist(12, .medium)).foregroundColor(t.secondary).lineLimit(1) }
            Text(g.averageText(decimals: c.options.decimals) ?? "").tight(size, .bold).foregroundColor(t.text).widgetAccentable()
        }
    }

    private var tall: Bool { family == .systemLarge || family == .systemExtraLarge }

    @ViewBuilder
    private func automatic(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        switch family {
        case .systemSmall: small(c, g, t)
        case .systemMedium: medium(c, g, t)
        case .systemExtraLarge: large(c, g, t, rows: 8)
        default: large(c, g, t, rows: 5)
        }
    }

    /// Without a semester average (a school that has none) the newest grades stand in.
    @ViewBuilder
    private func averageOnly(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        if g.average == nil {
            newest(c, g, t)
        } else {
            let size: CGFloat = family == .systemSmall ? 64 : (family == .systemMedium ? 76 : (family == .systemLarge ? 120 : 150))
            VStack(alignment: .leading, spacing: 0) {
                if c.options.label { Text(c.str.get("semesterAverage")).font(geist(12, .medium)).foregroundColor(t.secondary).lineLimit(1) }
                Spacer(minLength: 0)
                Text(g.averageText(decimals: c.options.decimals) ?? "").tight(size, .bold).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                if !c.options.label { Spacer(minLength: 0) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func averageGraph(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        if g.average == nil || g.sparkline.count < 2 {
            averageOnly(c, g, t)
        } else if family == .systemMedium {
            HStack(alignment: .bottom, spacing: 14) {
                average(c, g, t, size: 56)
                Sparkline(points: g.sparkline, color: t.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                average(c, g, t, size: family == .systemSmall ? 52 : 84)
                Sparkline(points: g.sparkline, color: t.accent).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// The newest grades, one big one in the small widget.
    @ViewBuilder
    private func newest(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        if let first = g.pills.first, family == .systemSmall {
            VStack(alignment: .leading, spacing: 0) {
                Text(first.subject.isEmpty ? first.title : first.subject).font(geist(13, .medium)).foregroundColor(t.secondary).lineLimit(2)
                Spacer(minLength: 0)
                Text(first.text).tight(64, .bold).foregroundColor(t.tone(first.tone) == t.secondary ? t.text : t.tone(first.tone)).lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            let rows = family == .systemMedium ? 3 : (family == .systemLarge ? 6 : 8)
            VStack(alignment: .leading, spacing: 8) {
                if c.options.label { Text(c.str.get("newGrades")).font(geist(12, .medium)).foregroundColor(t.secondary) }
                if g.pills.isEmpty { Text(c.str.get("noGrades")).font(geist(13)).foregroundColor(t.secondary) }
                ForEach(Array(g.pills.prefix(rows).enumerated()), id: \.offset) { _, p in
                    HStack(spacing: 8) {
                        GradePill(text: p.text, tone: p.tone, theme: t, size: 13)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(p.subject.isEmpty ? p.title : p.subject).font(geist(13, .semibold)).foregroundColor(t.text).lineLimit(1)
                            if !p.subject.isEmpty { Text(p.title).font(geist(11)).foregroundColor(t.secondary).lineLimit(1) }
                        }
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// Every subject on the shared grade line; the small widgets keep to the first rows and drop the counts.
    @ViewBuilder
    private func subjects(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        if tall {
            large(c, g, t, rows: family == .systemExtraLarge ? 8 : 5)
        } else {
            let rows = family == .systemSmall ? 2 : 3
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(g.rows.prefix(rows).enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(r.name).font(geist(12, .medium)).foregroundColor(t.text).lineLimit(1)
                            Spacer(minLength: 4)
                            if let v = r.grade, let tone = r.tone { GradePill(text: GradeMath.format(v), tone: tone, theme: t, size: 11) }
                        }
                        GradeLine(row: r, scale: g.scale, theme: t).frame(height: 22)
                    }
                }
                Spacer(minLength: 0)
            }
            .background(FourLine(scale: g.scale, theme: t))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    /// One subject: its grade as the number, and its grades on the line.
    @ViewBuilder
    private func oneSubject(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        if let r = g.row(named: c.options.subject) {
            let value = (r.exact ?? r.grade).map { GradeMath.format($0, decimals: c.options.decimals) } ?? "\u{2013}"
            let ink = r.tone.map { t.tone($0) == t.secondary ? t.text : t.tone($0) } ?? t.text
            let size: CGFloat = family == .systemSmall ? 56 : (family == .systemMedium ? 64 : 110)
            VStack(alignment: .leading, spacing: 4) {
                Text(r.name).font(geist(family == .systemSmall ? 13 : 16, .semibold)).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text(value).tight(size, .bold).foregroundColor(ink).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                GradeLine(row: r, scale: g.scale, theme: t).frame(height: 26)
                if tall { ScaleLabels(scale: g.scale, theme: t) }
            }
            .background(alignment: .bottom) { FourLine(scale: g.scale, theme: t).frame(height: tall ? 44 : 30) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            empty(c, t)
        }
    }

    private func small(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            average(c, g, t, size: 52)
            Spacer(minLength: 0)
            Sparkline(points: g.sparkline, color: t.accent).frame(height: 44)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                average(c, g, t, size: 46)
                Spacer(minLength: 0)
                Sparkline(points: g.sparkline, color: t.accent).frame(height: 40)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(c.str.get("newGrades")).font(geist(12, .medium)).foregroundColor(t.secondary)
                if g.pills.isEmpty {
                    Text(c.str.get("noGrades")).font(geist(13)).foregroundColor(t.secondary)
                }
                ForEach(Array(g.pills.prefix(3).enumerated()), id: \.offset) { _, p in
                    HStack(spacing: 8) {
                        GradePill(text: p.text, tone: p.tone, theme: t, size: 13)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(p.subject).font(geist(13, .semibold)).foregroundColor(t.text).lineLimit(1)
                            Text(p.title).font(geist(11)).foregroundColor(t.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func countText(_ c: Ctx, _ n: Int) -> String {
        n == 1 ? c.str.get("gradesCountOne") : c.str.fill("gradesCount", ["n": String(n)])
    }

    private func large(_ c: Ctx, _ g: GradesModel, _ t: Theme, rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom, spacing: 16) {
                average(c, g, t, size: 34)
                Sparkline(points: g.sparkline, color: t.accent).frame(height: 40)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(g.rows.prefix(rows).enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .center) {
                            // The dashed line at 4 runs behind the words: they sit on the page colour.
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.name).font(geist(13, .medium)).foregroundColor(t.text).lineLimit(1)
                                Text(countText(c, r.count)).font(geist(10)).foregroundColor(t.secondary).lineLimit(1)
                            }
                            .padding(.horizontal, 3)
                            .background(t.page)
                            Spacer()
                            if let v = r.grade, let tone = r.tone {
                                GradePill(text: GradeMath.format(v), tone: tone, theme: t, size: 12)
                            }
                        }
                        GradeLine(row: r, scale: g.scale, theme: t).frame(height: 26)
                    }
                }
            }
            .background(FourLine(scale: g.scale, theme: t))
            Spacer(minLength: 0)
            ScaleLabels(scale: g.scale, theme: t)
        }
    }
}

/// The trend as a smooth curve with a soft area below it. Mirrors the app's grade chart spark painter.
struct Sparkline: View {
    let points: [Double]
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let inset: CGFloat = 5
            guard points.count >= 2 else {
                var p = Path()
                p.move(to: CGPoint(x: inset, y: size.height / 2))
                p.addLine(to: CGPoint(x: size.width - inset, y: size.height / 2))
                ctx.stroke(p, with: .color(color.opacity(0.4)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                return
            }
            let w = size.width - 2 * inset
            let h = size.height - 2 * inset
            let step = w / CGFloat(points.count - 1)
            let pts = points.enumerated().map { CGPoint(x: inset + CGFloat($0.offset) * step, y: inset + h * CGFloat(1 - $0.element)) }

            var line = Path()
            line.move(to: pts[0])
            for i in 1..<pts.count {
                let a = pts[i - 1], b = pts[i]
                let mid = (a.x + b.x) / 2
                line.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
            }

            var area = line
            area.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: size.height))
            area.addLine(to: CGPoint(x: pts[0].x, y: size.height))
            area.closeSubpath()
            ctx.fill(area, with: .linearGradient(
                Gradient(colors: [color.opacity(0.22), color.opacity(0)]),
                startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 0, y: size.height)))

            ctx.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            let last = pts[pts.count - 1]
            let r: CGFloat = 3.5
            ctx.fill(Path(ellipseIn: CGRect(x: last.x - r, y: last.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
    }
}

/// The dashed line at 4, one line behind all rows.
struct FourLine: View {
    let scale: GradeScale
    let theme: Theme

    var body: some View {
        GeometryReader { g in
            Path { p in
                let x = 8 + (g.size.width - 16) * CGFloat(scale.fourPosition)
                p.move(to: CGPoint(x: x, y: 0))
                p.addLine(to: CGPoint(x: x, y: g.size.height))
            }
            .stroke(theme.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
    }
}

/// One subject on the shared grade line: a 1.5pt rail (the part left of 4 in the bad colour), the average tick, then
/// the dots on top with a ring in the page colour. The same position means the same grade in every row.
struct GradeLine: View {
    let row: GradesModel.Row
    let scale: GradeScale
    let theme: Theme

    var body: some View {
        Canvas { ctx, size in
            let inset: CGFloat = 8
            let w = size.width - 2 * inset
            let midY = size.height / 2
            func x(_ pos: Double) -> CGFloat { inset + w * CGFloat(pos) }
            let four = x(scale.fourPosition)

            var rail = Path()
            rail.move(to: CGPoint(x: four, y: midY))
            rail.addLine(to: CGPoint(x: inset + w, y: midY))
            ctx.stroke(rail, with: .color(theme.text.opacity(0.11)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
            var low = Path()
            low.move(to: CGPoint(x: inset, y: midY))
            low.addLine(to: CGPoint(x: four, y: midY))
            ctx.stroke(low, with: .color(theme.bad.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))

            if let tick = row.tickPosition {
                let bar = CGRect(x: x(tick) - 1.5, y: midY - 12, width: 3, height: 24)
                ctx.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(theme.text))
            }

            for d in row.dots {
                let r = CGFloat(d.radius)
                let rect = CGRect(x: x(d.position) - r, y: midY - r, width: 2 * r, height: 2 * r)
                ctx.fill(Path(ellipseIn: rect), with: .color(theme.tone(d.tone)))
                ctx.stroke(Path(ellipseIn: rect), with: .color(theme.page), lineWidth: 1.5)
            }
        }
    }
}

/// 3 / 4 / 6 under the chart, placed like the line above it.
struct ScaleLabels: View {
    let scale: GradeScale
    let theme: Theme

    var body: some View {
        GeometryReader { g in
            let inset: CGFloat = 8
            let w = g.size.width - 2 * inset
            ZStack(alignment: .topLeading) {
                ForEach([scale.low, 4.0, 6.0], id: \.self) { v in
                    Text(String(Int(v))).font(geist(10, .medium)).foregroundColor(theme.secondary)
                        .position(x: inset + w * CGFloat(scale.position(v)), y: 6)
                }
            }
        }
        .frame(height: 12)
    }
}
