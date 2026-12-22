import SwiftUI
import WidgetKit

/// Lock screen: the running or next lesson.
struct LockLessonView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        Group {
            if c.snapshot.isReady {
                content(c, c.day)
            } else {
                Text(c.str.get("openSchuly"))
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(c.snapshot.isReady ? DeepLink.day(c.fmt.isoDay(c.day.day)) : DeepLink.home)
    }

    @ViewBuilder
    private func content(_ c: Ctx, _ m: DayModel) -> some View {
        if let f = m.focus {
            let time = m.mode == .running ? c.str.until(c.fmt.time(f.effectiveEnd)) : c.fmt.time(f.start)
            switch family {
            case .accessoryInline:
                Text("\(f.title) \(time)")
            case .accessoryCircular:
                if m.mode == .running {
                    Gauge(value: m.progress) {
                        Text(c.str.get("now"))
                    } currentValueLabel: {
                        Text(c.fmt.time(f.effectiveEnd)).font(.system(size: 11, weight: .semibold))
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                } else {
                    ZStack {
                        AccessoryWidgetBackground()
                        Text(c.fmt.time(f.start)).font(.system(size: 14, weight: .semibold)).minimumScaleFactor(0.6)
                    }
                }
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Text(m.mode == .running ? c.str.get("now") : c.str.get("next")).font(.system(size: 11, weight: .medium)).widgetAccentable()
                    Text(f.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    Text([time, f.testName ?? roomText(f)].compactMap { $0 }.joined(separator: "  ")).font(.system(size: 12)).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            switch family {
            case .accessoryInline: Text(m.mode == .holiday ? c.str.get("holidays") : c.str.get("done"))
            case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Text("Schuly").font(.system(size: 11, weight: .semibold)) }
            default: Text(m.mode == .holiday ? c.str.get("holidays") : (m.mode == .empty ? c.nothing("noLessons") : c.str.get("done"))).font(.system(size: 15, weight: .semibold))
            }
        }
    }
}

/// Lock screen: the semester average.
struct LockAverageView: View {
    let entry: SnapEntry

    var body: some View {
        let c = Ctx(entry)
        let g = GradesModel(c.snapshot.grades)
        Group {
            if c.snapshot.isReady, let avg = g.average {
                Gauge(value: min(6, max(1, avg)), in: 1...6) {
                    Text(c.str.get("semesterAverage"))
                } currentValueLabel: {
                    Text(g.averageText ?? "").font(.system(size: 15, weight: .semibold))
                }
                .gaugeStyle(.accessoryCircular)
            } else {
                ZStack { AccessoryWidgetBackground(); Text("Schuly").font(.system(size: 11, weight: .semibold)) }
            }
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(c.snapshot.isReady ? DeepLink.grades : DeepLink.home)
    }
}
