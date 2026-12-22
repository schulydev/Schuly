import Foundation

/// The instants at which a widget's content changes without the app running.
public enum Boundaries {
    /// Start and end of every lesson and every local midnight in (now, now + horizon].
    public static func instants(agenda: [AgendaEntry], now: Date, horizon: TimeInterval = 36 * 3600, tick: TimeInterval? = nil, calendar cal: Calendar) -> [Date] {
        let limit = now.addingTimeInterval(horizon)
        var all: [Date] = []
        for e in agenda where e.isSlot {
            all.append(e.start)
            all.append(e.effectiveEnd)
            if let tick = tick, tick > 0 {
                var t = e.start.addingTimeInterval(tick)
                while t < e.effectiveEnd { all.append(t); t = t.addingTimeInterval(tick) }
            }
        }
        var midnight = cal.startOfDay(for: now)
        while midnight <= limit {
            all.append(midnight)
            midnight = cal.date(byAdding: .day, value: 1, to: midnight)!
        }
        let inside = all.filter { $0 > now && $0 <= limit }
        return Array(Set(inside)).sorted()
    }

    public struct Plan: Equatable {
        public var entries: [Date]
        /// When WidgetKit should ask for a new timeline (.after).
        public var reload: Date
    }

    /// One timeline entry for now and one per boundary within `window`; reload at the last entry, never later than
    /// 4 hours and never sooner than 15 minutes.
    public static func plan(agenda: [AgendaEntry], now: Date, window: TimeInterval = 6 * 3600, maxEntries: Int = 40, tick: TimeInterval? = nil, calendar cal: Calendar) -> Plan {
        let all = instants(agenda: agenda, now: now, horizon: window, tick: tick, calendar: cal)
        let boundaries = Array(all.prefix(maxEntries - 1))
        let lastEntry = boundaries.last ?? now.addingTimeInterval(4 * 3600)
        let reload = min(max(lastEntry, now.addingTimeInterval(15 * 60)), now.addingTimeInterval(4 * 3600))
        return Plan(entries: [now] + boundaries, reload: reload)
    }

    /// For widgets that only change with the day: now and the next midnight; reload an hour after midnight at the latest.
    public static func dayPlan(now: Date, calendar cal: Calendar) -> Plan {
        let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
        return Plan(entries: [now, midnight], reload: min(midnight.addingTimeInterval(60), now.addingTimeInterval(4 * 3600)))
    }
}
