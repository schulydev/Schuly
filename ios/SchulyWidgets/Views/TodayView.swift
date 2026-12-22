import SwiftUI
import WidgetKit

struct TodayView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        if c.snapshot.isReady {
            let m = c.day
            Themed(c.snapshot.accent) { t in
                if c.options.view == "week" && c.snapshot.agenda.contains(where: { $0.isSlot }) {
                    WeekGrid(c: c, theme: t, family: family)
                } else {
                    switch c.options.view {
                    case "lesson": lessonOnly(c, m, t)
                    case "next": lessonAndNext(c, m, t)
                    case "day": dayOnly(c, m, t)
                    default: automatic(c, m, t)
                    }
                }
            }
            .pageBackground(c.snapshot.accent)
            .widgetURL(link(c, m))
        } else {
            OpenSchulyView(snapshot: c.snapshot)
        }
    }

    // MARK: text pieces

    private func link(_ c: Ctx, _ m: DayModel) -> URL {
        switch m.mode {
        case .running, .next, .nextDay, .done: return DeepLink.day(c.fmt.isoDay(m.day))
        default: return DeepLink.timetable
        }
    }

    private func heading(_ c: Ctx, _ m: DayModel) -> String {
        switch m.mode {
        case .running: return c.str.get("now")
        case .next: return c.str.get("next")
        case .nextDay:
            switch m.label {
            case .tomorrow: return c.str.get("tomorrow")
            case .weekday(let d): return c.fmt.weekdayLong(d)
            case .today: return c.str.get("next")
            }
        case .holiday: return c.str.get("holidays")
        case .done: return c.str.get("today")
        case .empty: return c.str.get("today")
        }
    }

    /// "until 09:15" for a running lesson, the start time otherwise. No countdown: timelines refresh at boundaries.
    private func timeText(_ c: Ctx, _ m: DayModel, _ e: AgendaEntry) -> String {
        m.mode == .running ? c.str.until(c.fmt.time(e.effectiveEnd)) : c.fmt.time(e.start)
    }

    private func stateTitle(_ c: Ctx, _ m: DayModel) -> String {
        switch m.mode {
        case .holiday: return m.holidayTitle ?? c.str.get("holidays")
        case .done: return c.str.get("done")
        default: return c.nothing("noLessons")
        }
    }

    /// Room and teacher as far as the widget is set to show them.
    private func detail(_ e: AgendaEntry, _ c: Ctx) -> String? {
        let parts = [c.options.room ? roomText(e) : nil, c.options.teacher ? e.teacher.flatMap { $0.isEmpty ? nil : $0 } : nil].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private func holidayLine(_ c: Ctx, _ m: DayModel) -> String? {
        guard m.mode == .holiday, let last = m.holidayLastDay else { return nil }
        return c.str.holidayUntil(c.fmt.dayMonth(last))
    }

    // MARK: building blocks

    /// The holiday name, breaking only between word parts and sized by its longest part.
    private func holidayTitle(_ c: Ctx, _ m: DayModel, _ t: Theme, width: Double, maxSize: CGFloat) -> some View {
        let title = stateTitle(c, m)
        let size = CGFloat(Wrap.fontSize(for: title, width: width, min: 15, max: Double(maxSize)))
        return VStack(alignment: .leading, spacing: 3) {
            Text(Wrap.softBreaks(title)).tight(size).foregroundColor(t.text).lineLimit(3).minimumScaleFactor(0.8)
            if let line = holidayLine(c, m) { Text(line).font(geist(13)).foregroundColor(t.secondary) }
        }
    }

    @ViewBuilder
    private func focus(_ c: Ctx, _ m: DayModel, _ t: Theme, title: CGFloat, width: Double = 120) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if m.focus != nil || m.mode == .holiday {
                Text(heading(c, m)).font(geist(12, .medium)).foregroundColor(t.secondary)
                Spacer(minLength: 2)
            }
            if let f = m.focus {
                if f.type == .test { TypeTag(type: .test, str: c.str, theme: t) }
                Text(f.title).tight(title).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
                if let n = f.testName { Text(n).font(geist(12, .medium)).foregroundColor(t.test).lineLimit(1) }
                HStack(spacing: 8) {
                    Text(timeText(c, m, f)).font(geist(13, .medium)).foregroundColor(t.text)
                    if let r = detail(f, c) { Text(r).font(geist(13)).foregroundColor(t.secondary).lineLimit(1) }
                }
                if m.mode == .running {
                    ProgressBar(value: m.progress, track: t.muted, fill: t.accent).padding(.top, 6)
                }
            } else if m.mode == .holiday {
                holidayTitle(c, m, t, width: width, maxSize: title + 4)
            } else {
                Text(stateTitle(c, m)).font(geist(15, .semibold)).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: m.focus == nil && m.mode != .holiday ? .topLeading : .leading)
    }

    /// In holidays: the first school day after them with its lessons, else the next entries of `upcoming`.
    @ViewBuilder
    private func afterHoliday(_ c: Ctx, _ m: DayModel, _ t: Theme, limit: Int) -> some View {
        if let day = m.afterDay, !m.afterLessons.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(c.str.get("nextSchoolDay")) \(c.fmt.dateShort(day))").font(geist(12, .medium)).foregroundColor(t.secondary).lineLimit(1)
                ForEach(Array(m.afterLessons.prefix(limit)), id: \.id) { e in
                    HStack(spacing: 8) {
                        Text(c.fmt.time(e.start)).font(geist(12, .medium)).foregroundColor(t.secondary).frame(width: 38, alignment: .leading)
                        Text(e.title).font(geist(14, .semibold)).foregroundColor(e.type == .test ? t.test : t.text).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                        if let r = detail(e, c) { Text(r).font(geist(12)).foregroundColor(t.secondary).lineLimit(1) }
                    }
                }
            }
        } else {
            let items = UpcomingModel(snapshot: c.snapshot, now: c.now, calendar: c.cal).items
                .filter { !($0.type == .holiday && $0.title == m.holiday?.title) }
            VStack(alignment: .leading, spacing: 6) {
                if items.isEmpty {
                    Text(c.nothing("nothingComing")).font(geist(13)).foregroundColor(t.secondary)
                }
                ForEach(Array(items.prefix(limit).enumerated()), id: \.offset) { _, i in
                    HStack(spacing: 10) {
                        DayTile(weekday: c.fmt.weekdayShort(i.tileDate), day: c.fmt.dayNumber(i.tileDate), theme: t, size: 34)
                        Text(i.title).font(geist(13, .semibold)).foregroundColor(t.text).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    // MARK: views

    @ViewBuilder
    private func automatic(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        switch family {
        case .systemSmall: small(c, m, t)
        case .systemMedium: medium(c, m, t)
        case .systemExtraLarge: extraLarge(c, m, t)
        default: large(c, m, t)
        }
    }

    /// The one lesson, as large as the widget allows.
    private func lessonOnly(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        let big = family == .systemSmall || family == .systemMedium
        return focus(c, m, t, title: big ? 22 : 34, width: big ? 120 : 260)
    }

    @ViewBuilder
    private func lessonAndNext(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        if family == .systemSmall { lessonOnly(c, m, t) } else { medium(c, m, t) }
    }

    /// The day as the app's timeline, in any size; the small ones keep to the next rows.
    @ViewBuilder
    private func dayOnly(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        switch family {
        case .systemSmall, .systemMedium:
            VStack(alignment: .leading, spacing: 6) {
                Text(heading(c, m)).tight(family == .systemSmall ? 16 : 18).foregroundColor(t.text).lineLimit(1)
                if m.mode == .holiday { holidayTitle(c, m, t, width: 120, maxSize: 20) } else { timeline(c, m, t, limit: 3) }
                Spacer(minLength: 0)
            }
        case .systemExtraLarge: extraLarge(c, m, t)
        default: large(c, m, t)
        }
    }

    private func small(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        focus(c, m, t, title: 22, width: 120)
    }

    private func medium(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 14) {
            focus(c, m, t, title: 22, width: 110)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 8) {
                if m.mode == .holiday {
                    afterHoliday(c, m, t, limit: 3)
                    Spacer(minLength: 0)
                } else if m.following.isEmpty {
                    Spacer(minLength: 0)
                    Text(c.str.get("done")).font(geist(13)).foregroundColor(t.secondary)
                    Spacer(minLength: 0)
                } else {
                    ForEach(Array(m.following.prefix(3)), id: \.id) { e in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(e.title).font(geist(14, .semibold)).foregroundColor(e.type == .test ? t.test : t.text).lineLimit(1)
                            if let n = e.testName { Text(n).font(geist(11, .medium)).foregroundColor(t.test).lineLimit(1) }
                            HStack(spacing: 6) {
                                Text(c.fmt.time(e.start)).font(geist(12, .medium)).foregroundColor(t.secondary)
                                if let r = detail(e, c) { Text(r).font(geist(12)).foregroundColor(t.secondary) }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func large(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            timelineHeader(c, m, t)
            if m.mode == .holiday {
                holidayTitle(c, m, t, width: 260, maxSize: 30)
                Rectangle().fill(t.hairline).frame(height: 1)
                afterHoliday(c, m, t, limit: 6)
            } else {
                timeline(c, m, t, limit: 8)
            }
            Spacer(minLength: 0)
        }
    }

    private func extraLarge(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 20) {
            focus(c, m, t, title: 30, width: 230).frame(maxWidth: 260)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 10) {
                timelineHeader(c, m, t)
                if m.mode == .holiday {
                    afterHoliday(c, m, t, limit: 8)
                } else {
                    timeline(c, m, t, limit: 12)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func timelineHeader(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(heading(c, m)).tight(24).foregroundColor(t.text)
            Spacer()
            Text(c.fmt.dateShort(m.day)).font(geist(13, .medium)).foregroundColor(t.secondary)
        }
    }

    @ViewBuilder
    private func timeline(_ c: Ctx, _ m: DayModel, _ t: Theme, limit: Int) -> some View {
        let rows = visible(m.rows.filter { keep($0, c.options) }, limit: limit)
        if rows.isEmpty {
            Text(stateTitle(c, m)).font(geist(15, .semibold)).foregroundColor(t.text).lineLimit(1)
        } else {
            // Rows touch each other so the rail runs through them without a gap.
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows, id: \.id) { row in rowView(row, m, c, t) }
            }
        }
    }

    private func keep(_ row: DayModel.Row, _ o: WidgetOptions) -> Bool {
        switch row {
        case .gap: return o.breaks
        case .lesson(_, let s): return o.past || s != .past
        case .marker: return true
        }
    }

    /// Rows that are over stay as long as the day fits and drop out first when it does not.
    private func visible(_ rows: [DayModel.Row], limit: Int) -> [DayModel.Row] {
        var out = rows
        while out.count > limit, let first = out.first {
            if case .lesson(_, let s) = first, s != .past { break }
            out.removeFirst()
        }
        while let first = out.first, case .gap = first, out.count > 1 { out.removeFirst() }
        return Array(out.prefix(limit))
    }

    @ViewBuilder
    private func rowView(_ row: DayModel.Row, _ m: DayModel, _ c: Ctx, _ t: Theme) -> some View {
        switch row {
        case .lesson(let e, let state):
            let dim = state == .past
            HStack(alignment: .center, spacing: 8) {
                Text(c.fmt.time(e.start)).font(geist(12, .medium)).foregroundColor(t.secondary).frame(width: 38, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(e.title).font(geist(14, .semibold))
                            .foregroundColor(dim ? t.secondary : (e.type == .test ? t.test : t.text)).lineLimit(1)
                        if e.type == .test { TypeTag(type: .test, str: c.str, theme: t) }
                    }
                    if let n = e.testName { Text(n).font(geist(11, .medium)).foregroundColor(dim ? t.secondary : t.test).lineLimit(1) }
                    else if let r = detail(e, c) { Text(r).font(geist(11)).foregroundColor(t.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4).padding(.horizontal, state == .running ? 6 : 0)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(state == .running ? t.muted : Color.clear))
            .padding(.leading, 22)
            .background(alignment: .leading) {
                Rail(kind: state == .running ? .running(m.progress) : .lesson(done: dim), theme: t, accent: t.accent).frame(width: 16)
            }
        case .gap(let start, let end):
            let lunch = DayModel.isLunch(start: start, end: end, calendar: c.cal)
            HStack(spacing: 8) {
                Text(c.str.get(lunch ? "lunchBreak" : "breakLabel")).font(geist(11, .medium)).foregroundColor(t.secondary).lineLimit(1)
                Rectangle().fill(t.hairline).frame(height: 1)
            }
            .padding(.vertical, 3)
            .padding(.leading, 22)
            .background(alignment: .leading) { Rail(kind: .gap, theme: t, accent: t.accent).frame(width: 16) }
        case .marker(let e):
            HStack(spacing: 8) {
                TypeTag(type: e.type, str: c.str, theme: t)
                Text(e.title).font(geist(12, .medium)).foregroundColor(t.text).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .padding(.leading, 22)
            .background(alignment: .leading) { Rail(kind: .marker(t.entry(e.type)), theme: t, accent: t.accent).frame(width: 16) }
        }
    }
}

/// The app's timeline rail: a thin vertical line, a ring per lesson, a diamond for breaks and, for the running
/// lesson, a filled accent dot with the line drawn in the accent up to the lesson's progress.
struct Rail: View {
    enum Kind {
        case lesson(done: Bool)
        case running(Double)
        case gap
        case marker(Color)
    }

    let kind: Kind
    let theme: Theme
    let accent: Color

    var body: some View {
        Canvas { ctx, size in
            let x = size.width / 2
            let midY = size.height / 2
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            ctx.stroke(line, with: .color(theme.text.opacity(0.14)), lineWidth: 1.5)

            switch kind {
            case .running(let p):
                var done = Path()
                done.move(to: CGPoint(x: x, y: 0))
                done.addLine(to: CGPoint(x: x, y: size.height * CGFloat(min(1, max(0, p)))))
                ctx.stroke(done, with: .color(accent), lineWidth: 2)
                let r: CGFloat = 5
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: midY - r, width: 2 * r, height: 2 * r)), with: .color(accent))
            case .lesson(let done):
                let r: CGFloat = 4
                let rect = CGRect(x: x - r, y: midY - r, width: 2 * r, height: 2 * r)
                ctx.fill(Path(ellipseIn: rect), with: .color(theme.page))
                ctx.stroke(Path(ellipseIn: rect), with: .color(theme.text.opacity(done ? 0.3 : 0.65)), lineWidth: 1.5)
            case .gap:
                var d = Path()
                let r: CGFloat = 3.5
                d.move(to: CGPoint(x: x, y: midY - r))
                d.addLine(to: CGPoint(x: x + r, y: midY))
                d.addLine(to: CGPoint(x: x, y: midY + r))
                d.addLine(to: CGPoint(x: x - r, y: midY))
                d.closeSubpath()
                ctx.fill(d, with: .color(theme.page))
                ctx.stroke(d, with: .color(theme.secondary), lineWidth: 1.2)
            case .marker(let color):
                let r: CGFloat = 3
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: midY - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
        }
    }
}
