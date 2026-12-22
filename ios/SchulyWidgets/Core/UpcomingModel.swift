import Foundation

public struct UpcomingModel: Equatable {
    public struct Item: Equatable {
        public var type: EntryType
        public var title: String
        public var place: String?
        public var start: Date
        public var end: Date?
        /// The date the tile shows: the start, or today for something that is already on.
        public var tileDate: Date
        public var daysLeft: Int
    }

    public var items: [Item]

    public var nextTest: Item? { items.first { $0.type == .test } }

    /// Tests, events and holidays still ahead: the snapshot's list plus today's entries of the agenda, so the
    /// widget stays right as time passes. Sorted by start, at most `limit`.
    public init(snapshot: Snapshot, now: Date, calendar cal: Calendar, limit: Int = 6, tests: Bool = true, events: Bool = true, holidays: Bool = true) {
        let today = cal.startOfDay(for: now)
        var raw: [UpcomingEntry] = snapshot.upcoming
        for e in snapshot.agenda where e.type != .lesson {
            raw.append(UpcomingEntry(type: e.type, title: e.title, place: e.place, start: e.start, end: e.end))
        }
        var seen = Set<String>()
        var out: [Item] = []
        for u in raw.sorted(by: { $0.start < $1.start }) {
            if (u.type == .test && !tests) || (u.type == .event && !events) || (u.type == .holiday && !holidays) { continue }
            // Over: after its end; without an end a holiday lasts its day, anything else is a moment.
            let over: Bool
            if let e = u.end { over = e <= now } else if u.type == .holiday { over = cal.startOfDay(for: u.start) < today } else { over = u.start <= now }
            if over { continue }
            let key = "\(u.type.rawValue)|\(u.title)|\(u.start.timeIntervalSince1970)"
            if !seen.insert(key).inserted { continue }
            let tile = max(u.start, now)
            let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: tile)).day ?? 0
            out.append(Item(type: u.type, title: u.title, place: u.place, start: u.start, end: u.end, tileDate: tile, daysLeft: max(0, days)))
        }
        items = Array(out.prefix(limit))
    }
}
