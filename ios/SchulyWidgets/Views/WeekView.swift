import SwiftUI
import WidgetKit

/// The week as a glance: a column per day, lessons plain, tests red, the running one outlined in the accent.
struct WeekGrid: View {
    let c: Ctx
    let theme: Theme
    let family: WidgetFamily

    var body: some View {
        let week = WeekModel.make(agenda: c.snapshot.agenda, now: c.now, calendar: c.cal)
        GeometryReader { g in
            let tall = g.size.height >= 170
            let hours = g.size.width >= 230 && tall
            let x0: CGFloat = hours ? 20 : 0
            let top: CGFloat = tall ? 34 : 16
            let col = (g.size.width - x0) / CGFloat(week.days.count)
            let hourH = (g.size.height - top) / CGFloat(week.to - week.from)
            let at: (Date) -> CGFloat = { top + (hourOf($0) - CGFloat(week.from)) * hourH }
            let today = c.cal.startOfDay(for: c.now)

            ZStack(alignment: .topLeading) {
                if hours {
                    ForEach(Array(stride(from: week.from, to: week.to, by: hourH < 18 ? 2 : 1)), id: \.self) { h in
                        let y = top + CGFloat(h - week.from) * hourH
                        Rectangle().fill(theme.hairline).frame(width: g.size.width - x0, height: 1).offset(x: x0, y: y)
                        Text("\(h)").font(geist(10)).foregroundColor(theme.secondary).frame(width: 14, alignment: .trailing).offset(x: 0, y: y - 6)
                    }
                }
                ForEach(Array(week.days.enumerated()), id: \.offset) { i, d in
                    let isToday = d == today
                    let x = x0 + CGFloat(i) * col
                    let name = c.fmt.weekdayShort(d)
                    VStack(spacing: 0) {
                        Text(col < 28 ? String(name.prefix(1)) : name).font(geist(tall ? 10.5 : 10, isToday ? .semibold : .medium))
                            .foregroundColor(isToday ? theme.accent : theme.secondary).lineLimit(1)
                        if tall { Text(c.fmt.dayNumber(d)).font(geist(14, .semibold)).foregroundColor(isToday ? theme.accent : theme.text) }
                    }
                    .frame(width: col, height: top - 2, alignment: .top)
                    .offset(x: x, y: 0)
                    ForEach(week.blocks[i], id: \.entry.id) { b in
                        block(b, x: x, col: col, at: at)
                    }
                    if isToday, let ny = nowLine(week, i, at) {
                        Capsule().fill(theme.accent).frame(width: col - 2, height: 1.5).offset(x: x + 1, y: ny)
                    }
                }
            }
        }
    }

    private func hourOf(_ d: Date) -> CGFloat {
        let p = c.cal.dateComponents([.hour, .minute], from: d)
        return CGFloat(p.hour ?? 0) + CGFloat(p.minute ?? 0) / 60
    }

    private func nowLine(_ week: WeekModel, _ i: Int, _ at: (Date) -> CGFloat) -> CGFloat? {
        let h = Int(hourOf(c.now))
        guard h >= week.from && h < week.to else { return nil }
        if week.blocks[i].contains(where: { $0.entry.start <= c.now && $0.entry.effectiveEnd > c.now }) { return nil }
        return at(c.now)
    }

    private func block(_ b: WeekModel.Block, x: CGFloat, col: CGFloat, at: (Date) -> CGFloat) -> some View {
        let e = b.entry
        let gap: CGFloat = col < 24 ? 1.5 : 2
        let wide = (col - 2 * gap) / CGFloat(b.lanes)
        let by = at(e.start) + 0.75
        let bh = max(at(e.effectiveEnd) - at(e.start) - 1.5, 3)
        let over = e.effectiveEnd <= c.now
        let running = !over && e.start <= c.now
        let test = e.type == .test
        let room = c.options.room ? roomText(e) : nil
        let words = wide >= 34 && bh >= 13
        let radius = min(6, min(bh, wide) / 3)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack(alignment: .topLeading) {
            shape.fill(test ? theme.test.opacity(0.22) : theme.muted)
            if running { shape.strokeBorder(theme.accent, lineWidth: 1.2).widgetAccentable() }
            if words {
                VStack(alignment: .leading, spacing: 0) {
                    Text(e.title).font(geist(10.5, .medium)).foregroundColor(over ? theme.secondary : (test ? theme.test : theme.text)).lineLimit(bh >= 36 ? 3 : (bh >= 24 ? 2 : 1))
                    if let r = room, bh >= 38 { Text(r).font(geist(9)).foregroundColor(theme.secondary).lineLimit(1) }
                }
                .padding(.horizontal, 3.5).padding(.vertical, 2)
            } else if running || test {
                shape.fill(test ? theme.test : theme.accent)
            }
        }
        .frame(width: wide - (b.lanes > 1 ? 1 : 0), height: bh, alignment: .topLeading)
        .opacity(over ? 0.55 : 1)
        .offset(x: x + gap + CGFloat(b.lane) * wide, y: by)
    }
}
