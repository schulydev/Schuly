import SwiftUI
import WidgetKit

/// The calm state for a signed out snapshot: tap opens the app.
struct OpenSchulyView: View {
    let snapshot: Snapshot
    var compact = false

    var body: some View {
        let str = Strings(snapshot.strings, locale: snapshot.locale)
        Themed(snapshot.accent) { t in
            VStack(alignment: .leading, spacing: 4) {
                Text("Schuly").font(geist(compact ? 12 : 13, .medium)).foregroundColor(t.secondary)
                Spacer(minLength: 0)
                Text(str.get("openSchuly")).tight(compact ? 16 : 22).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .pageBackground(snapshot.accent)
        .widgetURL(DeepLink.home)
    }
}

/// A flat bar: track and fill, no decoration.
struct ProgressBar: View {
    let value: Double
    let track: Color
    let fill: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule().fill(fill).frame(width: max(height, g.size.width * CGFloat(min(1, max(0, value)))))
                    .widgetAccentable()
            }
        }
        .frame(height: height)
    }
}

/// Small weekday over a big day number in a muted rounded tile.
struct DayTile: View {
    let weekday: String
    let day: String
    let theme: Theme
    var size: CGFloat = 46

    var body: some View {
        VStack(spacing: 0) {
            Text(weekday.uppercased()).font(geist(size * 0.2, .medium)).foregroundColor(theme.secondary)
            Text(day).tight(size * 0.46).foregroundColor(theme.text)
        }
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(theme.muted))
    }
}

/// A grade pill in its tone colour; the number carries the meaning, the colour only backs it.
struct GradePill: View {
    let text: String
    let tone: Tone
    let theme: Theme
    var size: CGFloat = 14

    var body: some View {
        let fill: Color = tone == .neutral ? theme.muted : theme.tone(tone)
        let ink: Color = tone == .neutral ? theme.text : theme.onTone
        Text(text).font(geist(size, .semibold)).foregroundColor(ink)
            .padding(.horizontal, size * 0.7).padding(.vertical, size * 0.3)
            .background(Capsule().fill(fill))
    }
}

/// A small marker next to a type name, so the type never relies on colour alone.
struct TypeTag: View {
    let type: EntryType
    let str: Strings
    let theme: Theme

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(theme.entry(type)).frame(width: 6, height: 6)
            Text(str.typeName(type)).font(geist(11, .medium)).foregroundColor(theme.entry(type))
        }
    }
}

func roomText(_ e: AgendaEntry) -> String? {
    guard let p = e.place, !p.isEmpty else { return nil }
    return p
}
