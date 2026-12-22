import AppIntents
import WidgetKit

// The options of each widget as AppIntent parameters. Every intent maps onto WidgetOptions (Core), which is all the views know.
// The raw values of the view enums are the view names of the Android widgets.

protocol ConfiguredIntent: WidgetConfigurationIntent {
    var options: WidgetOptions { get }
}

enum ThemeChoice: String, AppEnum {
    case system, light, dark

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Theme")
    static let caseDisplayRepresentations: [ThemeChoice: DisplayRepresentation] = [
        .system: DisplayRepresentation(title: "System"),
        .light: DisplayRepresentation(title: "Light"),
        .dark: DisplayRepresentation(title: "Dark"),
    ]

    var mode: ThemeMode { ThemeMode(rawValue: rawValue) ?? .system }
}

enum TodayViewChoice: String, AppEnum {
    case auto, lesson, next, day, week

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "View")
    static let caseDisplayRepresentations: [TodayViewChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Automatic"),
        .lesson: DisplayRepresentation(title: "Lesson"),
        .next: DisplayRepresentation(title: "Lesson and next"),
        .day: DisplayRepresentation(title: "Day"),
        .week: DisplayRepresentation(title: "Week"),
    ]
}

enum GradesViewChoice: String, AppEnum {
    case auto, average, graph, newest, subjects, subject

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "View")
    static let caseDisplayRepresentations: [GradesViewChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Automatic"),
        .average: DisplayRepresentation(title: "Average"),
        .graph: DisplayRepresentation(title: "Average with graph"),
        .newest: DisplayRepresentation(title: "New grades"),
        .subjects: DisplayRepresentation(title: "Subjects"),
        .subject: DisplayRepresentation(title: "One subject"),
    ]
}

enum UpcomingViewChoice: String, AppEnum {
    case auto, next, list

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "View")
    static let caseDisplayRepresentations: [UpcomingViewChoice: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "Automatic"),
        .next: DisplayRepresentation(title: "Countdown"),
        .list: DisplayRepresentation(title: "List"),
    ]
}

enum StudentIdViewChoice: String, AppEnum {
    case card, plain

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "View")
    static let caseDisplayRepresentations: [StudentIdViewChoice: DisplayRepresentation] = [
        .card: DisplayRepresentation(title: "Card"),
        .plain: DisplayRepresentation(title: "Plain"),
    ]
}

/// The subjects of the saved snapshot.
struct SubjectOptions: DynamicOptionsProvider {
    func results() async throws -> [String] { Snapshot.load().grades.subjects.map { $0.name } }
}

struct TodayIntent: ConfiguredIntent {
    static let title: LocalizedStringResource = "Today"
    static let description = IntentDescription("Choose what the Today widget shows.")

    @Parameter(title: "View", default: .auto) var view: TodayViewChoice
    @Parameter(title: "Room", default: true) var room: Bool
    @Parameter(title: "Teacher", default: true) var teacher: Bool
    @Parameter(title: "Breaks", default: true) var breaks: Bool
    @Parameter(title: "Past lessons", default: true) var past: Bool
    @Parameter(title: "Theme", default: .system) var theme: ThemeChoice
    @Parameter(title: "Fill with accent", default: false) var filled: Bool

    static var parameterSummary: some ParameterSummary {
        Switch(\.$view) {
            Case(.week) { Summary("Show \(\.$view)") { \.$room; \.$theme; \.$filled } }
            Case(.lesson) { Summary("Show \(\.$view)") { \.$room; \.$teacher; \.$theme; \.$filled } }
            Case(.next) { Summary("Show \(\.$view)") { \.$room; \.$teacher; \.$theme; \.$filled } }
            DefaultCase { Summary("Show \(\.$view)") { \.$room; \.$teacher; \.$breaks; \.$past; \.$theme; \.$filled } }
        }
    }

    var options: WidgetOptions {
        var o = WidgetOptions()
        o.view = view.rawValue; o.room = room; o.teacher = teacher; o.breaks = breaks; o.past = past
        o.theme = theme.mode; o.filled = filled
        return o
    }
}

struct GradesIntent: ConfiguredIntent {
    static let title: LocalizedStringResource = "Grades"
    static let description = IntentDescription("Choose what the Grades widget shows.")

    @Parameter(title: "View", default: .auto) var view: GradesViewChoice
    @Parameter(title: "Subject", optionsProvider: SubjectOptions()) var subject: String?
    @Parameter(title: "Two decimals", default: false) var twoDecimals: Bool
    @Parameter(title: "Label", default: true) var label: Bool
    @Parameter(title: "Theme", default: .system) var theme: ThemeChoice
    @Parameter(title: "Fill with accent", default: false) var filled: Bool

    static var parameterSummary: some ParameterSummary {
        Switch(\.$view) {
            Case(.subject) { Summary("Show \(\.$view)") { \.$subject; \.$twoDecimals; \.$theme; \.$filled } }
            Case(.newest) { Summary("Show \(\.$view)") { \.$label; \.$theme; \.$filled } }
            DefaultCase { Summary("Show \(\.$view)") { \.$label; \.$twoDecimals; \.$theme; \.$filled } }
        }
    }

    var options: WidgetOptions {
        var o = WidgetOptions()
        o.view = view.rawValue; o.subject = subject; o.decimals = twoDecimals ? 2 : 1; o.label = label
        o.theme = theme.mode; o.filled = filled
        return o
    }
}

struct UpcomingIntent: ConfiguredIntent {
    static let title: LocalizedStringResource = "Upcoming"
    static let description = IntentDescription("Choose what the Upcoming widget shows.")

    @Parameter(title: "View", default: .auto) var view: UpcomingViewChoice
    @Parameter(title: "Tests", default: true) var tests: Bool
    @Parameter(title: "Events", default: true) var events: Bool
    @Parameter(title: "Holidays", default: true) var holidays: Bool
    @Parameter(title: "Theme", default: .system) var theme: ThemeChoice
    @Parameter(title: "Fill with accent", default: false) var filled: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Show \(\.$view)") { \.$tests; \.$events; \.$holidays; \.$theme; \.$filled }
    }

    var options: WidgetOptions {
        var o = WidgetOptions()
        o.view = view.rawValue; o.tests = tests; o.events = events; o.holidays = holidays
        o.theme = theme.mode; o.filled = filled
        return o
    }
}

struct StudentIdIntent: ConfiguredIntent {
    static let title: LocalizedStringResource = "Student ID"
    static let description = IntentDescription("Choose how the student ID widget looks.")

    @Parameter(title: "View", default: .card) var view: StudentIdViewChoice
    @Parameter(title: "Name", default: true) var name: Bool
    @Parameter(title: "School", default: true) var school: Bool
    @Parameter(title: "Theme", default: .system) var theme: ThemeChoice
    @Parameter(title: "Fill with accent", default: false) var filled: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Show \(\.$view)") { \.$name; \.$school; \.$theme; \.$filled }
    }

    var options: WidgetOptions {
        var o = WidgetOptions()
        o.view = view.rawValue; o.name = name; o.school = school
        o.theme = theme.mode; o.filled = filled
        return o
    }
}

/// One provider for every configurable widget. `timeAware` widgets get an entry at each lesson boundary.
struct ConfiguredProvider<C: ConfiguredIntent>: AppIntentTimelineProvider {
    typealias Intent = C
    typealias Entry = SnapEntry

    var timeAware: Bool

    func placeholder(in context: Context) -> SnapEntry {
        SnapEntry(date: Date(), snapshot: Sample.snapshot())
    }

    func snapshot(for configuration: C, in context: Context) async -> SnapEntry {
        let s = Snapshot.load()
        return SnapEntry(date: Date(), snapshot: (context.isPreview && !s.isReady) ? Sample.snapshot() : s, options: configuration.options)
    }

    func timeline(for configuration: C, in context: Context) async -> Timeline<SnapEntry> {
        snapshotTimeline(Snapshot.load(), timeAware: timeAware, options: configuration.options)
    }
}
