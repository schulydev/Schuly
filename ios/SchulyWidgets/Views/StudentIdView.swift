import SwiftUI
import WidgetKit

/// A shortcut to the student ID page. Never shows the card itself or its QR code.
struct StudentIdView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        if c.snapshot.isReady && c.snapshot.caps.studentId {
            Themed(c.snapshot.accent) { t in
                if family == .systemSmall { small(c, t) } else { medium(c, t) }
            }
            .pageBackground(c.snapshot.accent, inverse: family != .systemSmall)
            .widgetURL(DeepLink.studentId)
        } else {
            OpenSchulyView(snapshot: c.snapshot)
        }
    }

    private func small(_ c: Ctx, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold)).foregroundColor(t.secondary)
            Spacer(minLength: 0)
            Text(c.str.get("studentId")).tight(24).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
            if let n = c.snapshot.student?.name { Text(n).font(geist(12)).foregroundColor(t.secondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// The inverted card: light on dark, dark on light, name and school.
    private func medium(_ c: Ctx, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(c.str.get("studentId")).font(geist(12, .medium)).foregroundColor(t.onInverseSecondary)
                Spacer()
                Image(systemName: "arrow.up.right").font(.system(size: 14, weight: .semibold)).foregroundColor(t.onInverseSecondary)
            }
            Spacer(minLength: 0)
            Text(c.snapshot.student?.name ?? "Schuly").tight(30).foregroundColor(t.onInverse).lineLimit(1).minimumScaleFactor(0.6)
            if let s = c.snapshot.student?.school { Text(s).font(geist(14)).foregroundColor(t.onInverseSecondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
