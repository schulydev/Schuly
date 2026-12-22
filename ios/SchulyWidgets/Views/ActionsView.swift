import SwiftUI
import WidgetKit

struct ActionsView: View {
    let entry: ActionEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snapshot
        let str = Strings(s.strings, locale: s.locale)
        if s.isReady {
            Themed(s.accent) { t in
                if family == .systemSmall { small(str, t) } else { medium(str, t) }
            }
            .pageBackground(s.accent)
            .widgetURL(family == .systemSmall ? (entry.configuration.action.available(s.caps) ? entry.configuration.action.url : DeepLink.home) : DeepLink.home)
        } else {
            OpenSchulyView(snapshot: s)
        }
    }

    @ViewBuilder
    private func small(_ str: Strings, _ t: Theme) -> some View {
        let a = entry.configuration.action
        if a.available(entry.snapshot.caps) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: a.symbol).font(.system(size: 22, weight: .medium)).foregroundColor(t.text).widgetAccentable()
                Spacer(minLength: 0)
                Text(str.get(a.stringKey)).tight(22).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading) {
                Spacer(minLength: 0)
                Text(str.get("openSchuly")).tight(22).foregroundColor(t.text)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func medium(_ str: Strings, _ t: Theme) -> some View {
        let kinds = [ActionKind.studentId, .authenticator, .reportAbsence, .timetable].filter { $0.available(entry.snapshot.caps) }
        return HStack(spacing: 10) {
            ForEach(kinds, id: \.rawValue) { k in
                Link(destination: k.url) {
                    VStack(spacing: 8) {
                        Image(systemName: k.symbol).font(.system(size: 21, weight: .medium)).foregroundColor(t.text)
                            .frame(width: 56, height: 56)
                            .background(Circle().fill(t.muted))
                            .widgetAccentable()
                        Text(str.get(k.shortKey)).font(geist(11, .medium)).foregroundColor(t.text)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 60)
                    }
                    .frame(width: 60)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}
