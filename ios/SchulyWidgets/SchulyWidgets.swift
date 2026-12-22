import SwiftUI
import WidgetKit

@main
struct SchulyWidgetBundle: WidgetBundle {
    var body: some Widget {
        SchulyTodayWidget()
        SchulyGradesWidget()
        SchulyUpcomingWidget()
        SchulyStudentIdWidget()
        SchulyActionsWidget()
        SchulyLockLessonWidget()
        SchulyLockAverageWidget()
    }
}

// The kind strings are what the Flutter side reloads; keep them exactly.

struct SchulyTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyToday", provider: SnapshotProvider(timeAware: true)) { TodayView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.today.name"))
            .description(LocalizedStringKey("widget.today.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct SchulyGradesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyGrades", provider: SnapshotProvider(timeAware: false)) { GradesView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.grades.name"))
            .description(LocalizedStringKey("widget.grades.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

struct SchulyUpcomingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyUpcoming", provider: SnapshotProvider(timeAware: false)) { UpcomingView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.upcoming.name"))
            .description(LocalizedStringKey("widget.upcoming.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct SchulyStudentIdWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyStudentId", provider: SnapshotProvider(timeAware: false)) { StudentIdView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.studentId.name"))
            .description(LocalizedStringKey("widget.studentId.description"))
            .supportedFamilies([.systemSmall, .systemMedium])
            .contentMarginsDisabled()
    }
}

struct SchulyActionsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "SchulyActions", intent: ActionConfigurationIntent.self, provider: ActionProvider()) { ActionsView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.actions.name"))
            .description(LocalizedStringKey("widget.actions.description"))
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SchulyLockLessonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyLockLesson", provider: SnapshotProvider(timeAware: true)) { LockLessonView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.lockLesson.name"))
            .description(LocalizedStringKey("widget.lockLesson.description"))
            .supportedFamilies([.accessoryInline, .accessoryRectangular, .accessoryCircular])
    }
}

struct SchulyLockAverageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SchulyLockAverage", provider: SnapshotProvider(timeAware: false)) { LockAverageView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.lockAverage.name"))
            .description(LocalizedStringKey("widget.lockAverage.description"))
            .supportedFamilies([.accessoryCircular])
    }
}
