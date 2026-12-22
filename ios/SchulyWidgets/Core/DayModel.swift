import Foundation

/// What the Today widget shows at a given instant. Pure function of snapshot, date and calendar.
public struct DayModel: Equatable {
    public enum Mode: Equatable {
        case running      // a lesson is on
        case next         // a lesson is still coming today
        case nextDay      // today is over, the next school day is shown
        case holiday      // holidays cover today and nothing else is coming today
        case done         // today is over and the snapshot has nothing later
        case empty        // nothing at all
    }

    public enum DayLabel: Equatable {
        case today
        case tomorrow
        case weekday(Date)
    }

    public enum LessonState: Equatable { case past, running, upcoming }

    public enum Row: Equatable {
        case lesson(AgendaEntry, LessonState)
        case marker(AgendaEntry)
        case gap(start: Date, end: Date)

        public var id: String {
            switch self {
            case .lesson(let e, _): return "l-" + e.id
            case .marker(let e): return "m-" + e.id
            case .gap(let s, _): return "g-\(s.timeIntervalSince1970)"
            }
        }
    }

    public var mode: Mode
    /// Local midnight of the day that is shown.
    public var day: Date
    public var label: DayLabel
    /// The running lesson, or else the next one of the shown day.
    public var focus: AgendaEntry?
    /// The lessons after the focus on the shown day.
    public var following: [AgendaEntry]
    /// 0...1 of the running lesson.
    public var progress: Double
    public var minutesLeft: Int?
    /// Minutes until the focus lesson starts (only when it starts later today).
    public var minutesUntil: Int?
    public var rows: [Row]
    public var holiday: AgendaEntry?
    /// Last day of the holiday.
    public var holidayLastDay: Date?
    /// In holidays: the first school day after them (local midnight) and its lessons, when the snapshot has them.
    public var afterDay: Date? = nil
    public var afterLessons: [AgendaEntry] = []

    public static let breakRange: ClosedRange<TimeInterval> = (5 * 60)...(120 * 60)

    public static func make(snapshot: Snapshot, now: Date, calendar cal: Calendar) -> DayModel {
        let today = cal.startOfDay(for: now)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: today)!
        let lessons = snapshot.agenda.filter { $0.isSlot }.sorted { $0.start < $1.start }
        let todays = lessons.filter { $0.start >= today && $0.start < tomorrow }

        func model(_ mode: Mode, day: Date, focus: AgendaEntry? = nil) -> DayModel {
            let dayLessons = lessons.filter { $0.start >= day && $0.start < cal.date(byAdding: .day, value: 1, to: day)! }
            var following: [AgendaEntry] = []
            var progress = 0.0
            var left: Int?
            var until: Int?
            if let f = focus {
                following = dayLessons.filter { $0.start > f.start }
                if mode == .running {
                    let total = f.effectiveEnd.timeIntervalSince(f.start)
                    progress = total > 0 ? min(1, max(0, now.timeIntervalSince(f.start) / total)) : 0
                    left = Int(ceil(f.effectiveEnd.timeIntervalSince(now) / 60))
                } else if mode == .next {
                    until = Int(ceil(f.start.timeIntervalSince(now) / 60))
                }
            }
            return DayModel(
                mode: mode, day: day, label: label(for: day, today: today, tomorrow: tomorrow, cal: cal), focus: focus,
                following: following, progress: progress, minutesLeft: left, minutesUntil: until,
                rows: rows(snapshot: snapshot, day: day, now: now, cal: cal), holiday: nil, holidayLastDay: nil)
        }

        if let running = todays.first(where: { $0.start <= now && now < $0.effectiveEnd }) {
            return model(.running, day: today, focus: running)
        }
        if let upcoming = todays.first(where: { $0.start > now }) {
            return model(.next, day: today, focus: upcoming)
        }

        let holiday = coveringHoliday(snapshot.agenda, day: today, cal: cal)
        if todays.isEmpty, let h = holiday { return holidayModel(model(.holiday, day: today), h, lessons, cal) }

        if let later = lessons.first(where: { $0.start >= tomorrow }) {
            let day = cal.startOfDay(for: later.start)
            return model(.nextDay, day: day, focus: later)
        }
        if let h = holiday { return holidayModel(model(.holiday, day: today), h, lessons, cal) }
        return model(todays.isEmpty ? .empty : .done, day: today)
    }

    // MARK: helpers

    static func label(for day: Date, today: Date, tomorrow: Date, cal: Calendar) -> DayLabel {
        if day == today { return .today }
        if day == tomorrow { return .tomorrow }
        return .weekday(day)
    }

    static func coveringHoliday(_ agenda: [AgendaEntry], day: Date, cal: Calendar) -> AgendaEntry? {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        return agenda.filter { $0.type == .holiday && $0.start < next && holidayEnd($0, cal) > day }
            .max { holidayEnd($0, cal) < holidayEnd($1, cal) }
    }

    /// Exclusive end of a holiday: without an end it covers the day of its start.
    static func holidayEnd(_ h: AgendaEntry, _ cal: Calendar) -> Date {
        if let e = h.end, e > h.start { return e }
        return cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: h.start))!
    }

    static func holidayModel(_ base: DayModel, _ h: AgendaEntry, _ lessons: [AgendaEntry], _ cal: Calendar) -> DayModel {
        var m = base
        m.mode = .holiday
        m.holiday = h
        // Ending at 00:00 means the day before was the last one; 23:59 means that day itself.
        m.holidayLastDay = cal.startOfDay(for: holidayEnd(h, cal).addingTimeInterval(-1))
        let from = cal.date(byAdding: .day, value: 1, to: m.holidayLastDay!)!
        if let first = lessons.first(where: { $0.start >= from }) {
            let d = cal.startOfDay(for: first.start)
            let next = cal.date(byAdding: .day, value: 1, to: d)!
            m.afterDay = d
            m.afterLessons = lessons.filter { $0.start >= d && $0.start < next }
        }
        return m
    }

    /// The timeline rows of one day: lessons with break gaps, tests and events as markers (a test during a
    /// lesson is attached to that lesson), holidays that cover the day as a marker.
    static func rows(snapshot: Snapshot, day: Date, now: Date, cal: Calendar) -> [Row] {
        let next = cal.date(byAdding: .day, value: 1, to: day)!
        let agenda = snapshot.agenda
        let lessons = agenda.filter { $0.isSlot && $0.start >= day && $0.start < next }.sorted { $0.start < $1.start }
        let others = agenda.filter { e in
            switch e.type {
            case .event: return e.start < next && (e.end ?? e.start) >= day
            case .holiday: return e.start < next && holidayEnd(e, cal) > day
            default: return false
            }
        }

        var items: [(Date, Int, Row)] = []
        for (i, l) in lessons.enumerated() {
            let end = l.effectiveEnd
            let state: LessonState = now >= end ? .past : (now >= l.start ? .running : .upcoming)
            items.append((l.start, 2, .lesson(l, state)))
            if i + 1 < lessons.count {
                let nextStart = lessons[i + 1].start
                let gap = nextStart.timeIntervalSince(end)
                if breakRange.contains(gap) { items.append((end, 3, .gap(start: end, end: nextStart))) }
            }
        }
        for o in others { items.append((max(o.start, day), o.type == .holiday ? 0 : 1, .marker(o))) }
        return items.sorted { a, b in a.0 != b.0 ? a.0 < b.0 : a.1 < b.1 }.map { $0.2 }
    }
}

extension DayModel {
    /// The holiday's own title, or nil when it is empty (callers fall back to the "holidays" string).
    public var holidayTitle: String? {
        guard let t = holiday?.title, !t.isEmpty else { return nil }
        return t
    }
}

extension DayModel {
    /// A break of at least 30 minutes that starts at or after 11:00 and ends at or before 13:30 is the lunch break.
    public static func isLunch(start: Date, end: Date, calendar cal: Calendar) -> Bool {
        guard end.timeIntervalSince(start) >= 30 * 60 else { return false }
        let s = cal.dateComponents([.hour, .minute], from: start)
        let e = cal.dateComponents([.hour, .minute], from: end)
        let sm = (s.hour ?? 0) * 60 + (s.minute ?? 0)
        let em = (e.hour ?? 0) * 60 + (e.minute ?? 0)
        return sm >= 11 * 60 && em <= 13 * 60 + 30 && em > sm
    }
}

/// Text helpers for the narrow widgets.
public enum Wrap {
    static let tails = ["unterricht", "prüfung", "pruefung", "ferien", "woche", "stunde", "test", "tag"]

    /// A soft hyphen before common compound tails of long words, so a line may break between word parts only, with a hyphen.
    public static func softBreaks(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { w -> String in
            let word = String(w)
            guard word.count > 12 else { return word }
            let lower = word.lowercased()
            for tail in tails where lower.hasSuffix(tail) && word.count > tail.count {
                let idx = word.index(word.endIndex, offsetBy: -tail.count)
                return String(word[..<idx]) + "\u{AD}" + String(word[idx...])
            }
            return word
        }.joined(separator: " ")
    }

    /// The longest unbreakable part (split on spaces and soft hyphens).
    public static func longestPart(_ text: String) -> Int {
        text.components(separatedBy: CharacterSet(charactersIn: " \u{AD}")).map { $0.count }.max() ?? 0
    }

    /// A font size so that the longest part fits `width` (about 0.56 em per character), within min...max.
    public static func fontSize(for text: String, width: Double, min lo: Double, max hi: Double) -> Double {
        let n = Double(Swift.max(1, longestPart(softBreaks(text))))
        return Swift.min(hi, Swift.max(lo, width / (n * 0.56)))
    }
}

public enum SchoolYear {
    /// August to July: "2026/27" for any date from 1 Aug 2026 to 31 Jul 2027.
    public static func label(_ d: Date, calendar cal: Calendar) -> String {
        let c = cal.dateComponents([.year, .month], from: d)
        let y = (c.month ?? 1) >= 8 ? (c.year ?? 2000) : (c.year ?? 2000) - 1
        return String(format: "%d/%02d", y, (y + 1) % 100)
    }
}
