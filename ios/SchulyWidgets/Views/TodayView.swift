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
                switch family {
                case .systemSmall: small(c, m, t)
                case .systemMedium: medium(c, m, t)
                case .systemExtraLarge: extraLarge(c, m, t)
                default: large(c, m, t)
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
        default: return c.str.get("noLessons")
        }
    }

    private func holidayLine(_ c: Ctx, _ m: DayModel) -> String? {
        guard m.mode == .holiday, let last = m.holidayLastDay else { return nil }
        return c.str.holidayUntil(c.fmt.dateShort(last))
    }

    // MARK: building blocks

    @ViewBuilder
    private func focus(_ c: Ctx, _ m: DayModel, _ t: Theme, title: CGFloat, showBar: Bool = true) -> some View {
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
                    if let r = roomText(f) { Text(r).font(geist(13)).foregroundColor(t.secondary) }
                }
                if m.mode == .running && showBar {
                    ProgressBar(value: m.progress, track: t.muted, fill: t.accent).padding(.top, 6)
                }
            } else if m.mode == .holiday {
                Text(stateTitle(c, m)).tight(title).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
                if let line = holidayLine(c, m) { Text(line).font(geist(13)).foregroundColor(t.secondary) }
            } else {
                Text(stateTitle(c, m)).font(geist(15, .semibold)).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: m.focus == nil && m.mode != .holiday ? .topLeading : .leading)
    }

    // MARK: families

    private func small(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        focus(c, m, t, title: 22)
    }

    private func medium(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 14) {
            focus(c, m, t, title: 22)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 8) {
                if m.following.isEmpty {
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
                                if let r = roomText(e) { Text(r).font(geist(12)).foregroundColor(t.secondary) }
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
            timeline(c, m, t, limit: 7)
            Spacer(minLength: 0)
        }
    }

    private func extraLarge(_ c: Ctx, _ m: DayModel, _ t: Theme) -> some View {
        HStack(alignment: .top, spacing: 20) {
            focus(c, m, t, title: 30).frame(maxWidth: 260)
            Rectangle().fill(t.hairline).frame(width: 1)
            VStack(alignment: .leading, spacing: 10) {
                timelineHeader(c, m, t)
                timeline(c, m, t, limit: 11)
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
        let rows = visible(m.rows, limit: limit)
        if rows.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(stateTitle(c, m)).font(geist(15, .semibold)).foregroundColor(t.text).lineLimit(1)
                if let line = holidayLine(c, m) { Text(line).font(geist(13)).foregroundColor(t.secondary) }
            }
        } else {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(rows, id: \.id) { row in rowView(row, c, t) }
            }
        }
    }

    /// Past rows drop out first when the day does not fit.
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
    private func rowView(_ row: DayModel.Row, _ c: Ctx, _ t: Theme) -> some View {
        switch row {
        case .lesson(let e, let state):
            HStack(alignment: .center, spacing: 10) {
                Text(c.fmt.time(e.start)).font(geist(12, .medium)).foregroundColor(t.secondary).frame(width: 38, alignment: .leading)
                Capsule().fill(state == .running ? t.accent : (e.type == .test ? t.test : t.muted))
                    .frame(width: 3, height: 26)
                    .widgetAccentable(state == .running)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Text(e.title).font(geist(14, .semibold))
                            .foregroundColor(state == .past ? t.secondary : (e.type == .test ? t.test : t.text)).lineLimit(1)
                        if e.type == .test { TypeTag(type: .test, str: c.str, theme: t) }
                    }
                    if let n = e.testName { Text(n).font(geist(11, .medium)).foregroundColor(t.test).lineLimit(1) }
                    else if let r = roomText(e) { Text(r).font(geist(11)).foregroundColor(t.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2).padding(.horizontal, state == .running ? 6 : 0)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(state == .running ? t.muted : Color.clear))
        case .gap:
            HStack(spacing: 8) {
                Text(c.str.get("breakLabel")).font(geist(11, .medium)).foregroundColor(t.secondary).frame(width: 38, alignment: .leading)
                Rectangle().fill(t.hairline).frame(height: 1)
            }
            .padding(.vertical, 1)
        case .marker(let e):
            HStack(spacing: 10) {
                Color.clear.frame(width: 38, height: 1)
                TypeTag(type: e.type, str: c.str, theme: t)
                Text(e.title).font(geist(12, .medium)).foregroundColor(t.text).lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }
}
