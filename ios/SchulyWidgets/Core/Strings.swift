import Foundation

/// Localized texts come from the snapshot (`strings`); English defaults keep a widget readable when a key is missing.
public struct Strings: Equatable {
    public var map: [String: String]
    public var locale: String

    public init(_ map: [String: String] = [:], locale: String = "en") { self.map = map; self.locale = locale }

    public static let english: [String: String] = [
        "now": "Now",
        "next": "Next",
        "today": "Today",
        "tomorrow": "Tomorrow",
        "nextSchoolDay": "Next school day",
        "noLessons": "No lessons",
        "holidays": "Holidays",
        "holidayUntil": "until {date}",
        "openSchuly": "Open Schuly",
        "minLeft": "{n} min left",
        "inMin": "in {n} min",
        "until": "until {time}",
        "done": "Done for today",
        "semesterAverage": "Semester average",
        "noGrades": "No grades yet",
        "nothingComing": "Nothing coming up",
        "daysLeft0": "today",
        "daysLeft1": "tomorrow",
        "daysLeftN": "in {n} days",
        "test": "Test",
        "event": "Event",
        "holiday": "Holiday",
        "studentId": "Student ID",
        "authenticator": "Authenticator",
        "reportAbsence": "Report absence",
        "timetable": "Timetable",
        "breakLabel": "Break",
        "newGrades": "New grades",
        // Not in the contract list: the snapshot may supply them, these are the fallbacks.
        "lunchBreak": "Lunch break",
        "gradesCount": "{n} grades",
        "gradesCountOne": "1 grade",
        "shortStudentId": "ID",
        "shortAuthenticator": "Codes",
        "shortReportAbsence": "Absence",
        "shortTimetable": "Timetable",
        "grades": "Grades",
        "absences": "Absences",
        "documents": "Documents",
        "home": "Home",
        "shortGrades": "Grades",
        "shortAbsences": "Absences",
        "shortDocuments": "Files",
        "shortHome": "Home",
    ]

    public static let german: [String: String] = [
        "now": "Jetzt", "next": "Als Nächstes", "today": "Heute", "tomorrow": "Morgen", "nextSchoolDay": "Nächster Schultag",
        "noLessons": "Kein Unterricht", "holidays": "Ferien", "holidayUntil": "bis {date}", "openSchuly": "Schuly öffnen",
        "until": "bis {time}", "done": "Für heute fertig", "semesterAverage": "Schnitt", "noGrades": "Noch keine Noten",
        "nothingComing": "Nichts in Sicht", "daysLeft0": "heute", "daysLeft1": "morgen", "daysLeftN": "in {n} Tagen",
        "test": "Prüfung", "event": "Anlass", "holiday": "Ferien", "studentId": "Lernendenausweis", "authenticator": "Authenticator",
        "reportAbsence": "Absenz melden", "timetable": "Stundenplan", "breakLabel": "Pause", "newGrades": "Neue Noten",
        "lunchBreak": "Mittagspause", "gradesCount": "{n} Noten", "gradesCountOne": "1 Note",
        "shortStudentId": "Ausweis", "shortAuthenticator": "Codes", "shortReportAbsence": "Absenz", "shortTimetable": "Plan",
        "grades": "Noten", "absences": "Absenzen", "documents": "Dokumente", "home": "Start",
        "shortGrades": "Noten", "shortAbsences": "Absenzen", "shortDocuments": "Dateien", "shortHome": "Start",
    ]

    public func get(_ key: String) -> String {
        if let v = map[key], !v.isEmpty { return v }
        if locale.hasPrefix("de"), let v = Strings.german[key] { return v }
        return Strings.english[key] ?? key
    }

    /// Replaces {n}, {date}, {time} (any {name}) in the pattern for `key`.
    public func fill(_ key: String, _ values: [String: String]) -> String {
        var out = get(key)
        for (k, v) in values { out = out.replacingOccurrences(of: "{\(k)}", with: v) }
        return out
    }

    public func minLeft(_ n: Int) -> String { fill("minLeft", ["n": String(n)]) }
    public func inMin(_ n: Int) -> String { fill("inMin", ["n": String(n)]) }
    public func until(_ time: String) -> String { fill("until", ["time": time]) }
    public func holidayUntil(_ date: String) -> String { fill("holidayUntil", ["date": date]) }

    public func daysLeft(_ days: Int) -> String {
        switch days {
        case ...0: return get("daysLeft0")
        case 1: return get("daysLeft1")
        default: return fill("daysLeftN", ["n": String(days)])
        }
    }

    public func typeName(_ type: EntryType) -> String {
        switch type {
        case .lesson: return get("timetable")
        case .test: return get("test")
        case .event: return get("event")
        case .holiday: return get("holiday")
        }
    }
}

/// Date and time text in the snapshot locale and the calendar's time zone.
public struct Fmt {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar, localeId: String) {
        self.calendar = calendar
        self.locale = Locale(identifier: localeId)
    }

    private func make(_ template: String?, fixed: String? = nil) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        if let fixed = fixed { f.dateFormat = fixed } else if let t = template { f.setLocalizedDateFormatFromTemplate(t) }
        return f
    }

    public func time(_ d: Date) -> String { make(nil, fixed: "HH:mm").string(from: d) }
    public func weekdayShort(_ d: Date) -> String { make("EEE").string(from: d) }
    public func weekdayLong(_ d: Date) -> String { make("EEEE").string(from: d) }
    public func dayNumber(_ d: Date) -> String { make(nil, fixed: "d").string(from: d) }
    private var german: Bool { locale.identifier.hasPrefix("de") }
    /// "6 Nov" in English, "6. Nov." in German.
    public func dayMonth(_ d: Date) -> String { make(nil, fixed: german ? "d. MMM" : "d MMM").string(from: d) }
    /// "Fri, 6 Nov" in English, "Fr, 6. Nov." in German (weekday without its trailing dot).
    public func dateShort(_ d: Date) -> String {
        var wd = weekdayShort(d)
        if wd.hasSuffix(".") { wd.removeLast() }
        return "\(wd), \(dayMonth(d))"
    }
    /// yyyy-MM-dd for the /timetable?day= deep link.
    public func isoDay(_ d: Date) -> String { make(nil, fixed: "yyyy-MM-dd").string(from: d) }
}

public enum DeepLink {
    public static let scheme = "schulywidget"
    public static func url(_ path: String) -> URL { URL(string: "\(scheme)://open/\(path)")! }
    public static let home = url("home")
    public static let timetable = url("timetable")
    public static let grades = url("grades")
    public static let absences = url("absences")
    public static let documents = url("documents")
    public static let account = url("account")
    public static let studentId = url("studentId")
    public static let authenticator = url("authenticator")
    public static let reportAbsence = url("reportAbsence")
    public static func day(_ iso: String) -> URL { url("timetable?day=\(iso)") }
}
