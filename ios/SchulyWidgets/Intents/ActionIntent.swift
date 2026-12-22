import AppIntents
import WidgetKit

/// The shortcuts the Actions widget offers. They only open screens of the app. Raw values are the Core `Shortcut` paths.
enum ActionKind: String, AppEnum {
    case studentId, authenticator, reportAbsence, timetable, grades, absences, documents, home

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Action")
    static let caseDisplayRepresentations: [ActionKind: DisplayRepresentation] = [
        .studentId: DisplayRepresentation(title: "Student ID"),
        .authenticator: DisplayRepresentation(title: "Authenticator"),
        .reportAbsence: DisplayRepresentation(title: "Report absence"),
        .timetable: DisplayRepresentation(title: "Timetable"),
        .grades: DisplayRepresentation(title: "Grades"),
        .absences: DisplayRepresentation(title: "Absences"),
        .documents: DisplayRepresentation(title: "Documents"),
        .home: DisplayRepresentation(title: "Home"),
    ]

    var shortcut: Shortcut { Shortcut(rawValue: rawValue) ?? .home }
}

enum ActionStyleChoice: String, AppEnum {
    case art, round, icon

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Style")
    static let caseDisplayRepresentations: [ActionStyleChoice: DisplayRepresentation] = [
        .art: DisplayRepresentation(title: "Picture"),
        .round: DisplayRepresentation(title: "Buttons"),
        .icon: DisplayRepresentation(title: "Icons"),
    ]
}

struct ActionConfigurationIntent: ConfiguredIntent {
    static let title: LocalizedStringResource = "Shortcuts"
    static let description = IntentDescription("Choose the shortcuts this widget opens.")

    @Parameter(title: "Style", default: .art) var style: ActionStyleChoice
    @Parameter(title: "Actions", default: [.authenticator], size: [.systemSmall: 4, .systemMedium: 8]) var actions: [ActionKind]
    @Parameter(title: "Labels", default: true) var label: Bool
    @Parameter(title: "Theme", default: .system) var theme: ThemeChoice
    @Parameter(title: "Fill with accent", default: false) var filled: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Open \(\.$actions)") { \.$style; \.$label; \.$theme; \.$filled }
    }

    var options: WidgetOptions {
        var o = WidgetOptions()
        o.style = ActionStyle(rawValue: style.rawValue) ?? .art
        o.actions = actions.map { $0.shortcut }
        o.label = label
        o.theme = theme.mode; o.filled = filled
        return o
    }
}

/// A tap on one of several actions in a small widget, which has only one link of its own.
struct OpenShortcutIntent: AppIntent {
    static let title: LocalizedStringResource = "Open"
    static let isDiscoverable = false

    @Parameter(title: "Action") var action: ActionKind

    init() {}
    init(_ action: ActionKind) { self.action = action }

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(action.shortcut.url))
    }
}
