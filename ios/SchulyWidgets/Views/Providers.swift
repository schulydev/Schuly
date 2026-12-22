import WidgetKit
import SwiftUI

/// One provider for every snapshot based widget. `timeAware` widgets get an entry at each lesson boundary
/// (and every 5 minutes inside a lesson so the progress stays right); the others change only at midnight.
func snapshotTimeline(_ s: Snapshot, timeAware: Bool, options: WidgetOptions = WidgetOptions()) -> Timeline<SnapEntry> {
    let now = Date()
    let cal = Calendar.current
    guard s.isReady else {
        return Timeline(entries: [SnapEntry(date: now, snapshot: s, options: options)], policy: .after(now.addingTimeInterval(3600)))
    }
    let plan = timeAware
        ? Boundaries.plan(agenda: s.agenda, now: now, tick: 5 * 60, calendar: cal)
        : Boundaries.dayPlan(now: now, calendar: cal)
    return Timeline(entries: plan.entries.map { SnapEntry(date: $0, snapshot: s, options: options) }, policy: .after(plan.reload))
}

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
        completion(snapshotTimeline(Snapshot.load(), timeAware: timeAware))
    }
}
