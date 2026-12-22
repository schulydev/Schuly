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
                    switch family {
                    case .systemSmall: small(c, g, t)
                    case .systemMedium: medium(c, g, t)
                    case .systemExtraLarge: large(c, g, t, rows: 8)
                    default: large(c, g, t, rows: 5)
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
            Text(c.str.get("semesterAverage")).font(geist(12, .medium)).foregroundColor(t.secondary).lineLimit(1)
            Text(g.averageText ?? "").tight(size, .bold).foregroundColor(t.text).widgetAccentable()
        }
    }

    private func small(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            average(c, g, t, size: 52)
            Spacer(minLength: 0)
            Sparkline(points: g.sparkline, color: t.accent, baseline: t.hairline).frame(height: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ c: Ctx, _ g: GradesModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                average(c, g, t, size: 46)
                Spacer(minLength: 0)
                Sparkline(points: g.sparkline, color: t.accent, baseline: t.hairline).frame(height: 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 7) {
                Text(c.str.get("newGrades")).font(geist(12, .medium)).foregroundColor(t.secondary)
                if g.pills.isEmpty {
                    Text(c.str.get("noGrades")).font(geist(13)).foregroundColor(t.secondary)
                }
                ForEach(Array(g.pills.enumerated()), id: \.offset) { _, p in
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

    private func large(_ c: Ctx, _ g: GradesModel, _ t: Theme, rows: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                average(c, g, t, size: 34)
                Spacer()
                if let label = g.label { Text(label).font(geist(12, .medium)).foregroundColor(t.secondary).lineLimit(1) }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(g.rows.prefix(rows).enumerated()), id: \.offset) { _, r in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(r.name).font(geist(12, .semibold)).foregroundColor(t.text).lineLimit(1)
                            Spacer()
                            if let v = r.grade { Text(GradeMath.format(v)).font(geist(12, .semibold)).foregroundColor(r.tone.map { t.tone($0) } ?? t.secondary) }
                        }
                        GradeLine(row: r, scale: g.scale, theme: t).frame(height: 18)
                    }
                }
            }
            Spacer(minLength: 0)
            ScaleLabels(scale: g.scale, theme: t)
        }
    }
}

/// The trend as a thin line, rising to the right when the average rises.
struct Sparkline: View {
    let points: [Double]
    let color: Color
    let baseline: Color

    var body: some View {
        Canvas { ctx, size in
            guard points.count >= 2 else {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: size.height / 2))
                p.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                ctx.stroke(p, with: .color(baseline), lineWidth: 1.5)
                return
            }
            let pad: CGFloat = 3
            let h = size.height - 2 * pad
            let step = size.width / CGFloat(points.count - 1)
            var path = Path()
            for (i, v) in points.enumerated() {
                let pt = CGPoint(x: CGFloat(i) * step, y: pad + h * CGFloat(1 - v))
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let last = points.last {
                let r: CGFloat = 3.5
                let c = CGPoint(x: size.width - r, y: pad + h * CGFloat(1 - last))
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
        }
    }
}

/// One subject on the shared grade line: dots per grade (radius from weight), a tick for the average and a dashed
/// line at 4. The same position means the same grade in every row.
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

            var base = Path()
            base.move(to: CGPoint(x: inset, y: midY))
            base.addLine(to: CGPoint(x: inset + w, y: midY))
            ctx.stroke(base, with: .color(theme.hairline), lineWidth: 1)

            var four = Path()
            four.move(to: CGPoint(x: x(scale.fourPosition), y: 0))
            four.addLine(to: CGPoint(x: x(scale.fourPosition), y: size.height))
            ctx.stroke(four, with: .color(theme.secondary.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))

            for d in row.dots {
                let r = CGFloat(d.radius) * 0.9
                let rect = CGRect(x: x(d.position) - r, y: midY - r, width: 2 * r, height: 2 * r)
                ctx.fill(Path(ellipseIn: rect), with: .color(theme.tone(d.tone).opacity(0.85)))
            }

            if let tick = row.tickPosition {
                let tx = x(tick)
                let bar = CGRect(x: tx - 1.25, y: 1, width: 2.5, height: size.height - 2)
                ctx.fill(Path(roundedRect: bar, cornerRadius: 1.25), with: .color(theme.accent))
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
