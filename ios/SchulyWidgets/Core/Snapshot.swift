import Foundation

// The snapshot the Flutter app writes into the shared app group (key "snapshot", one JSON string).
// Decoding is tolerant: missing optional fields fall back to defaults, broken list entries are dropped,
// an unknown version or state means signedOut.

public let schulyAppGroup = "group.com.schuly.app"
public let schulySnapshotKey = "snapshot"

extension KeyedDecodingContainer {
    func opt<T: Decodable>(_ key: Key) -> T? {
        return (try? decodeIfPresent(T.self, forKey: key)) ?? nil
    }
}

struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

private func decodeLossy<T: Decodable, K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> [T] {
    let list: [Lossy<T>] = c.opt(key) ?? []
    return list.compactMap { $0.value }
}

private func dateFromMs(_ ms: Double) -> Date { Date(timeIntervalSince1970: ms / 1000) }

public enum SnapshotState: String { case ready, signedOut }

public enum EntryType: String, Decodable {
    case lesson, test, event, holiday
}

public struct Accent: Equatable {
    public var dark: String
    public var light: String
    public static let fallback = Accent(dark: "#4EA8FF", light: "#0A6FD0")
    public init(dark: String, light: String) { self.dark = dark; self.light = light }
}

public struct Student: Equatable {
    public var name: String
    public var school: String?
    public init(name: String, school: String?) { self.name = name; self.school = school }
}

public struct Caps: Equatable {
    public var studentId: Bool
    public var absences: Bool
    public var documents: Bool
    public init(studentId: Bool = true, absences: Bool = true, documents: Bool = false) { self.studentId = studentId; self.absences = absences; self.documents = documents }
}

public struct AgendaEntry: Equatable, Decodable {
    public var id: String
    public var type: EntryType
    public var title: String
    public var place: String?
    public var teacher: String?
    /// The test's own name when it differs from the lesson title (type test only).
    public var testName: String?
    public var start: Date
    public var end: Date?

    public init(id: String, type: EntryType, title: String, place: String? = nil, teacher: String? = nil, testName: String? = nil, start: Date, end: Date? = nil) {
        self.id = id; self.type = type; self.title = title; self.place = place; self.teacher = teacher; self.testName = testName; self.start = start; self.end = end
    }

    enum CodingKeys: String, CodingKey { case id, type, title, place, teacher, testName, start, end }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(EntryType.self, forKey: .type)
        start = dateFromMs(try c.decode(Double.self, forKey: .start))
        let e: Double? = c.opt(.end)
        end = e.map(dateFromMs)
        title = c.opt(.title) ?? ""
        place = c.opt(.place)
        teacher = c.opt(.teacher)
        let tn: String? = c.opt(.testName)
        testName = (tn?.isEmpty ?? true) ? nil : tn
        id = c.opt(.id) ?? "\(type.rawValue)-\(start.timeIntervalSince1970)"
    }

    /// A test replaces the lesson in its slot, so lessons and tests are the slots of a day; events are not.
    public var isSlot: Bool { type == .lesson || type == .test }

    /// A lesson without an end lasts 45 minutes.
    public var effectiveEnd: Date { end ?? start.addingTimeInterval(45 * 60) }
}

public struct GradeDot: Equatable, Decodable {
    public var s: Double
    public var w: Double
    public init(s: Double, w: Double) { self.s = s; self.w = w }
    enum CodingKeys: String, CodingKey { case s, w }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        s = try c.decode(Double.self, forKey: .s)
        w = c.opt(.w) ?? 1
    }
}

public struct SubjectGrades: Equatable, Decodable {
    public var name: String
    public var grade: Double?
    public var exact: Double?
    public var dots: [GradeDot]
    public init(name: String, grade: Double?, exact: Double?, dots: [GradeDot]) { self.name = name; self.grade = grade; self.exact = exact; self.dots = dots }
    enum CodingKeys: String, CodingKey { case name, grade, exact, dots }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        grade = c.opt(.grade)
        exact = c.opt(.exact)
        dots = decodeLossy(c, .dots)
    }
}

public struct NewGrade: Equatable, Decodable {
    public var title: String
    public var subject: String
    public var score: Double
    public var date: Date?
    public init(title: String, subject: String, score: Double, date: Date? = nil) { self.title = title; self.subject = subject; self.score = score; self.date = date }
    enum CodingKeys: String, CodingKey { case title, subject, score, date }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        score = try c.decode(Double.self, forKey: .score)
        title = c.opt(.title) ?? ""
        subject = c.opt(.subject) ?? ""
        let d: Double? = c.opt(.date)
        date = d.map(dateFromMs)
    }
}

public struct Grades: Equatable, Decodable {
    public var label: String?
    public var average: Double?
    public var trend: [Double]
    public var subjects: [SubjectGrades]
    public var newest: [NewGrade]
    public static let empty = Grades(label: nil, average: nil, trend: [], subjects: [], newest: [])
    public init(label: String?, average: Double?, trend: [Double], subjects: [SubjectGrades], newest: [NewGrade]) {
        self.label = label; self.average = average; self.trend = trend; self.subjects = subjects; self.newest = newest
    }
    enum CodingKeys: String, CodingKey { case label, average, trend, subjects, newest }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = c.opt(.label)
        average = c.opt(.average)
        trend = c.opt(.trend) ?? []
        subjects = decodeLossy(c, .subjects)
        newest = decodeLossy(c, .newest)
    }
}

public struct UpcomingEntry: Equatable, Decodable {
    public var type: EntryType
    public var title: String
    public var place: String?
    public var start: Date
    public var end: Date?
    public init(type: EntryType, title: String, place: String? = nil, start: Date, end: Date? = nil) {
        self.type = type; self.title = title; self.place = place; self.start = start; self.end = end
    }
    enum CodingKeys: String, CodingKey { case type, title, place, start, end }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(EntryType.self, forKey: .type)
        start = dateFromMs(try c.decode(Double.self, forKey: .start))
        let e: Double? = c.opt(.end)
        end = e.map(dateFromMs)
        title = c.opt(.title) ?? ""
        place = c.opt(.place)
    }
}

public struct Snapshot: Equatable, Decodable {
    public static let supportedVersion = 1

    public var state: SnapshotState
    public var generated: Date?
    public var locale: String
    public var accent: Accent
    public var student: Student?
    public var caps: Caps
    public var agenda: [AgendaEntry]
    public var grades: Grades
    public var upcoming: [UpcomingEntry]
    public var strings: [String: String]

    public static let signedOut = Snapshot(state: .signedOut, generated: nil, locale: "en", accent: .fallback, student: nil, caps: Caps(), agenda: [], grades: .empty, upcoming: [], strings: [:])

    public init(state: SnapshotState, generated: Date?, locale: String, accent: Accent, student: Student?, caps: Caps, agenda: [AgendaEntry], grades: Grades, upcoming: [UpcomingEntry], strings: [String: String]) {
        self.state = state; self.generated = generated; self.locale = locale; self.accent = accent; self.student = student
        self.caps = caps; self.agenda = agenda; self.grades = grades; self.upcoming = upcoming; self.strings = strings
    }

    /// The app's kWidgetAgendaDaysAhead.
    static let daysAhead = 42.0

    /// The saved days have run out: that nothing is found says nothing, only opening the app does.
    public func ranOut(at now: Date) -> Bool {
        guard let generated else { return false }
        return now > generated.addingTimeInterval(Snapshot.daysAhead * 86_400)
    }

    enum CodingKeys: String, CodingKey { case v, state, generated, locale, accent, student, caps, agenda, grades, upcoming, strings }
    struct AccentKeys: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = try c.decode(Int.self, forKey: .v)
        guard version == Snapshot.supportedVersion else { throw DecodingError.dataCorruptedError(forKey: .v, in: c, debugDescription: "unknown version") }
        let rawState: String = c.opt(.state) ?? ""
        state = SnapshotState(rawValue: rawState) ?? .signedOut
        let g: Double? = c.opt(.generated)
        generated = g.map(dateFromMs)
        locale = c.opt(.locale) ?? "en"
        if let a = try? c.nestedContainer(keyedBy: AccentKeys.self, forKey: .accent) {
            let d: String? = (try? a.decodeIfPresent(String.self, forKey: AccentKeys(stringValue: "dark")!)) ?? nil
            let l: String? = (try? a.decodeIfPresent(String.self, forKey: AccentKeys(stringValue: "light")!)) ?? nil
            accent = Accent(dark: d ?? Accent.fallback.dark, light: l ?? Accent.fallback.light)
        } else {
            accent = .fallback
        }
        student = c.opt(.student).flatMap { (s: StudentDTO) in s.name.isEmpty ? nil : Student(name: s.name, school: s.school) }
        caps = c.opt(.caps).map { (x: CapsDTO) in Caps(studentId: x.studentId ?? true, absences: x.absences ?? true, documents: x.documents ?? false) } ?? Caps()
        agenda = decodeLossy(c, .agenda).sorted { $0.start < $1.start }
        grades = c.opt(.grades) ?? .empty
        upcoming = decodeLossy(c, .upcoming)
        strings = c.opt(.strings) ?? [:]
    }

    /// Anything that is not a readable version 1 snapshot is signed out.
    public static func parse(_ json: String?) -> Snapshot {
        guard let json = json, let data = json.data(using: .utf8) else { return .signedOut }
        return parse(data: data)
    }

    public static func parse(data: Data) -> Snapshot {
        guard let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return .signedOut }
        return s
    }

    public var isReady: Bool { state == .ready }

    /// Reads the shared app group. Without the group (or without a value) the user sees "Open Schuly".
    public static func load(suite: String = schulyAppGroup) -> Snapshot {
        let raw = UserDefaults(suiteName: suite)?.string(forKey: schulySnapshotKey)
        return parse(raw)
    }
}

private struct StudentDTO: Decodable {
    var name: String
    var school: String?
    enum CodingKeys: String, CodingKey { case name, school }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.opt(.name) ?? ""
        school = c.opt(.school)
    }
}

private struct CapsDTO: Decodable {
    var studentId: Bool?
    var absences: Bool?
    var documents: Bool?
}
