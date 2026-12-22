import AppIntents
import WidgetKit

/// The shortcuts the Actions widget offers. They only open screens of the app.
enum ActionKind: String, AppEnum {
    case studentId
    case authenticator
    case reportAbsence
    case timetable

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Action")
    static let caseDisplayRepresentations: [ActionKind: DisplayRepresentation] = [
        .studentId: DisplayRepresentation(title: "Student ID"),
        .authenticator: DisplayRepresentation(title: "Authenticator"),
        .reportAbsence: DisplayRepresentation(title: "Report absence"),
        .timetable: DisplayRepresentation(title: "Timetable"),
    ]

    var url: URL {
        switch self {
        case .studentId: return DeepLink.studentId
        case .authenticator: return DeepLink.authenticator
        case .reportAbsence: return DeepLink.reportAbsence
        case .timetable: return DeepLink.timetable
        }
    }

    var stringKey: String { rawValue }

    /// One short word for the round buttons.
    var shortKey: String {
        switch self {
        case .studentId: return "shortStudentId"
        case .authenticator: return "shortAuthenticator"
        case .reportAbsence: return "shortReportAbsence"
        case .timetable: return "shortTimetable"
        }
    }

    var symbol: String {
        switch self {
        case .studentId: return "person.text.rectangle"
        case .authenticator: return "lock.shield"
        case .reportAbsence: return "calendar.badge.exclamationmark"
        case .timetable: return "calendar"
        }
    }

    func available(_ caps: Caps) -> Bool {
        switch self {
        case .studentId: return caps.studentId
        case .reportAbsence: return caps.absences
        default: return true
        }
    }
}

struct ActionConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Action"
    static let description = IntentDescription("Choose the shortcut this widget opens.")

    @Parameter(title: "Action", default: .authenticator)
    var action: ActionKind
}

struct ActionEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    let configuration: ActionConfigurationIntent
}

struct ActionProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ActionEntry {
        ActionEntry(date: Date(), snapshot: Sample.snapshot(), configuration: ActionConfigurationIntent())
    }

    func snapshot(for configuration: ActionConfigurationIntent, in context: Context) async -> ActionEntry {
        let s = Snapshot.load()
        return ActionEntry(date: Date(), snapshot: (context.isPreview && !s.isReady) ? Sample.snapshot() : s, configuration: configuration)
    }

    func timeline(for configuration: ActionConfigurationIntent, in context: Context) async -> Timeline<ActionEntry> {
        let now = Date()
        return Timeline(entries: [ActionEntry(date: now, snapshot: Snapshot.load(), configuration: configuration)], policy: .after(now.addingTimeInterval(4 * 3600)))
    }
}
