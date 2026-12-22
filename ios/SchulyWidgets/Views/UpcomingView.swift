import SwiftUI
import WidgetKit

struct UpcomingView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        if c.snapshot.isReady {
            let m = UpcomingModel(snapshot: c.snapshot, now: c.now, calendar: c.cal)
            Themed(c.snapshot.accent) { t in
                if family == .systemSmall {
                    small(c, m, t)
                } else {
                    list(c, m, t, limit: family == .systemMedium ? 3 : 6)
                }
            }
            .pageBackground(c.snapshot.accent)
            .widgetURL(DeepLink.timetable)
        } else {
            OpenSchulyView(snapshot: c.snapshot)
        }
    }

    private func small(_ c: Ctx, _ m: UpcomingModel, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let n = m.nextTest {
                TypeTag(type: .test, str: c.str, theme: t)
                Spacer(minLength: 2)
                Text(n.title).font(geist(15, .semibold)).foregroundColor(t.text).lineLimit(n.title.contains(" ") ? 2 : 1).truncationMode(.tail)
                Text(c.fmt.dateShort(n.start)).font(geist(12)).foregroundColor(t.secondary)
                Spacer(minLength: 2)
                Text(c.str.daysLeft(n.daysLeft)).tight(26, .bold).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
            } else {
                Text(c.str.get("test")).font(geist(12, .medium)).foregroundColor(t.secondary)
                Spacer(minLength: 0)
                Text(c.nothing("nothingComing")).tight(20).foregroundColor(t.text)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func list(_ c: Ctx, _ m: UpcomingModel, _ t: Theme, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if m.items.isEmpty {
                Spacer(minLength: 0)
                Text(c.nothing("nothingComing")).tight(20).foregroundColor(t.text)
                Spacer(minLength: 0)
            } else {
                Spacer(minLength: 0)
                ForEach(Array(m.items.prefix(limit).enumerated()), id: \.offset) { _, i in
                    HStack(spacing: 12) {
                        DayTile(weekday: c.fmt.weekdayShort(i.tileDate), day: c.fmt.dayNumber(i.tileDate), theme: t, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(i.title).font(geist(14, .semibold)).foregroundColor(t.text).lineLimit(1).truncationMode(.tail)
                            HStack(spacing: 8) {
                                TypeTag(type: i.type, str: c.str, theme: t)
                                Text(c.str.daysLeft(i.daysLeft)).font(geist(11)).foregroundColor(t.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
