import Foundation

/// The week of the Today widget: a column per day, the slots of each as blocks.
public struct WeekModel: Equatable {
    /// A slot and its share of the column when several overlap.
    public struct Block: Equatable {
        public var entry: AgendaEntry
        public var lane: Int
        public var lanes: Int
    }

    /// Local midnights, Monday first.
    public var days: [Date]
    public var blocks: [[Block]]
    /// The hours the columns span.
    public var from: Int
    public var to: Int

    /// The week with the next lesson in it: this one until its last lesson is over. Monday to Friday, and the weekend only with lessons on it.
    public static func make(agenda: [AgendaEntry], now: Date, calendar cal: Calendar) -> WeekModel {
        let slots = agenda.filter { $0.isSlot }
        let first = slots.filter { $0.effectiveEnd > now }.map { cal.startOfDay(for: $0.start) }.min() ?? cal.startOfDay(for: now)
        let sinceMonday = (cal.component(.weekday, from: first) + 5) % 7
        let monday = cal.date(byAdding: .day, value: -sinceMonday, to: first)!
        let week = (0..<7).map { cal.date(byAdding: .day, value: $0, to: monday)! }
        func of(_ d: Date) -> [AgendaEntry] { slots.filter { cal.isDate($0.start, inSameDayAs: d) }.sorted { $0.start < $1.start } }
        let last = week.lastIndex { !of($0).isEmpty } ?? 0
        let days = Array(week.prefix(max(last, 4) + 1))
        func hour(_ d: Date) -> Double {
            let c = cal.dateComponents([.hour, .minute], from: d)
            return Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60
        }
        let from = slots.map { Int(hour($0.start).rounded(.down)) }.min() ?? 8
        let to = slots.map { Int(hour($0.effectiveEnd).rounded(.up)) }.max() ?? 17
        return WeekModel(days: days, blocks: days.map { lanes(of($0)) }, from: from, to: to > from ? to : from + 1)
    }

    /// Slots that overlap share the column side by side.
    public static func lanes(_ slots: [AgendaEntry]) -> [Block] {
        var out: [Block] = []
        var open: [(AgendaEntry, Int)] = []
        var ends: [Date] = []
        func close() {
            for (e, lane) in open { out.append(Block(entry: e, lane: lane, lanes: ends.count)) }
            open = []
            ends = []
        }
        for e in slots {
            if !ends.isEmpty && ends.allSatisfy({ $0 <= e.start }) { close() }
            if let free = ends.firstIndex(where: { $0 <= e.start }) {
                ends[free] = e.effectiveEnd
                open.append((e, free))
            } else {
                ends.append(e.effectiveEnd)
                open.append((e, ends.count - 1))
            }
        }
        close()
        return out
    }
}
