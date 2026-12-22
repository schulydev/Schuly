import WidgetKit
import SwiftUI

/// One provider for every snapshot based widget. `timeAware` widgets get an entry at each lesson boundary
/// (and every 5 minutes inside a lesson so the progress stays right); the others change only at midnight.
struct SnapshotProvider: TimelineProvider {
    var timeAware: Bool

    func placeholder(in context: Context) -> SnapEntry {
        SnapEntry(date: Date(), snapshot: Sample.snapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (SnapEntry) -> Void) {
        let s = Snapshot.load()
        completion(SnapEntry(date: Date(), snapshot: (context.isPreview && !s.isReady) ? Sample.snapshot() : s))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapEntry>) -> Void) {
        let now = Date()
        let s = Snapshot.load()
        let cal = Calendar.current
        guard s.isReady else {
            completion(Timeline(entries: [SnapEntry(date: now, snapshot: s)], policy: .after(now.addingTimeInterval(3600))))
            return
        }
        let plan = timeAware
            ? Boundaries.plan(agenda: s.agenda, now: now, tick: 5 * 60, calendar: cal)
            : Boundaries.dayPlan(now: now, calendar: cal)
        let entries = plan.entries.map { SnapEntry(date: $0, snapshot: s) }
        completion(Timeline(entries: entries, policy: .after(plan.reload)))
    }
}
