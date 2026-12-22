import Foundation

/// What a placed widget is configured to show, as plain values. The AppIntents of the extension map onto it, so the
/// views and the tests do not need the AppIntents framework. View names are the ones of the Android widgets.
public enum ThemeMode: String, Equatable { case system, light, dark }

public enum ActionStyle: String, Equatable { case art, round, icon }

/// Where an action leads (the path after schulywidget://open/).
public enum Shortcut: String, CaseIterable, Equatable {
    case studentId, authenticator, reportAbsence, timetable, grades, absences, documents, home

    public var url: URL { DeepLink.url(rawValue) }
    public var stringKey: String { rawValue }
    public var shortKey: String {
        switch self {
        case .studentId: return "shortStudentId"
        case .authenticator: return "shortAuthenticator"
        case .reportAbsence: return "shortReportAbsence"
        case .timetable: return "shortTimetable"
        case .grades: return "shortGrades"
        case .absences: return "shortAbsences"
        case .documents: return "shortDocuments"
        case .home: return "shortHome"
        }
    }

    public func available(_ caps: Caps) -> Bool {
        switch self {
        case .studentId: return caps.studentId
        case .reportAbsence, .absences: return caps.absences
        case .documents: return caps.documents
        default: return true
        }
    }

    /// The actions to draw: the asked ones this school offers, each once, at most `limit`; the first offered one when none is left.
    public static func pick(_ requested: [Shortcut], caps: Caps, limit: Int) -> [Shortcut] {
        var out: [Shortcut] = []
        for s in requested where s.available(caps) && !out.contains(s) { out.append(s) }
        if out.isEmpty, let first = allCases.first(where: { $0.available(caps) }) { out = [first] }
        return Array(out.prefix(max(1, limit)))
    }
}

public struct WidgetOptions: Equatable {
    public var theme: ThemeMode = .system
    /// The accent as the background instead of the page colour.
    public var filled = false
    /// "auto" or a view of the widget's family.
    public var view = "auto"
    public var room = true
    public var teacher = true
    public var breaks = true
    public var past = true
    public var label = true
    public var decimals = 1
    public var subject: String? = nil
    public var tests = true
    public var events = true
    public var holidays = true
    public var name = true
    public var school = true
    public var style: ActionStyle = .art
    public var actions: [Shortcut] = []

    public init() {}
}

/// How many rows and columns n cells take in a widget of this size: the split that leaves each cell the most room.
public enum Grid {
    public static func rows(_ n: Int, width w: Double, height h: Double) -> [Int] {
        if n <= 1 { return [max(0, n)] }
        func score(_ r: Int) -> Double {
            let c = (n + r - 1) / r
            return min(w / Double(c), h / Double(r) * 0.95) - Double(c * r - n) * 2
        }
        var best = 1
        for r in 1...n where score(r) > score(best) { best = r }
        let base = n / best
        // Rows that are not full come first, so the wider cells are on top.
        return (0..<best).map { base + ($0 >= best - n % best ? 1 : 0) }
    }
}
