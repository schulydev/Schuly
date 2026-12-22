import SwiftUI
import WidgetKit
import AppIntents

extension Shortcut {
    var symbol: String {
        switch self {
        case .studentId: return "person.text.rectangle"
        case .authenticator: return "lock.shield"
        case .reportAbsence: return "calendar.badge.exclamationmark"
        case .timetable: return "calendar"
        case .grades: return "list.bullet.rectangle"
        case .absences: return "clock"
        case .documents: return "doc.text"
        case .home: return "house"
        }
    }
}

/// One tile per action, laid out as a grid that gives each cell the most room. A single action fills the widget.
struct ActionsView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        let s = c.snapshot
        if s.isReady {
            let picked = Shortcut.pick(c.options.actions, caps: s.caps, limit: family == .systemSmall ? 4 : 8)
            Themed(s.accent) { t in
                GeometryReader { g in
                    grid(c, t, picked, g.size)
                }
            }
            .pageBackground(s.accent)
            .widgetURL(picked.count == 1 ? picked[0].url : DeepLink.home)
        } else {
            OpenSchulyView(snapshot: s)
        }
    }

    private func grid(_ c: Ctx, _ t: Theme, _ picked: [Shortcut], _ size: CGSize) -> some View {
        let tiles = c.options.style == .art && picked.count > 1
        let gap: CGFloat = tiles ? 8 : 0
        let rows = Grid.rows(picked.count, width: size.width, height: size.height)
        let ch = (size.height - gap * CGFloat(rows.count - 1)) / CGFloat(rows.count)
        return VStack(spacing: gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { r, n in
                let first = rows.prefix(r).reduce(0, +)
                let cw = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
                HStack(spacing: gap) {
                    ForEach(0..<n, id: \.self) { i in
                        tap(picked[first + i], count: picked.count) {
                            cell(c, t, picked[first + i], width: cw, height: ch, tile: tiles)
                        }
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    /// A link per action; the small widget has none, so its actions are buttons that open the link.
    @ViewBuilder
    private func tap<V: View>(_ s: Shortcut, count: Int, @ViewBuilder _ content: () -> V) -> some View {
        if count == 1 {
            content()
        } else if family == .systemSmall {
            Button(intent: OpenShortcutIntent(ActionKind(rawValue: s.rawValue) ?? .home)) { content() }.buttonStyle(.plain)
        } else {
            Link(destination: s.url) { content() }
        }
    }

    @ViewBuilder
    private func cell(_ c: Ctx, _ t: Theme, _ s: Shortcut, width w: CGFloat, height h: CGFloat, tile: Bool) -> some View {
        if c.options.style == .art && min(w, h) >= 54 {
            art(c, t, s, w, h, tile: tile)
        } else {
            plainCell(c, t, s, w, h)
        }
    }

    private func art(_ c: Ctx, _ t: Theme, _ s: Shortcut, _ w: CGFloat, _ h: CGFloat, tile: Bool) -> some View {
        let pad: CGFloat = w < 76 ? 7 : (w < 150 ? 11 : 15)
        let label = c.options.label
        let words: CGFloat = label ? (w < 150 ? 20 : 26) : 0
        let area = CGRect(x: pad, y: pad, width: w - 2 * pad, height: max(18, h - 2 * pad - words))
        return ZStack(alignment: .bottomLeading) {
            if tile { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(t.muted) }
            ActionArt(shortcut: s, theme: t, c: c, area: area)
            if label {
                Text(c.str.get(s.stringKey)).font(geist(w < 150 ? 13 : 16, .semibold)).foregroundColor(t.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.horizontal, pad).padding(.bottom, max(pad, 10) - 1)
            }
        }
        .frame(width: w, height: h)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(Rectangle())
    }

    /// A round button with its word, or the bare icon.
    private func plainCell(_ c: Ctx, _ t: Theme, _ s: Shortcut, _ w: CGFloat, _ h: CGFloat) -> some View {
        let label = c.options.label
        let round = c.options.style != .icon
        let wide = w > h * 1.7 && label
        let room = wide ? min(h - 16, 52) : min(w - 10, h - (label ? 26 : 10))
        let size = max(14, min(room, round ? 60 : 40))
        let symbol = Image(systemName: s.symbol).font(.system(size: round ? size * 0.46 : size * 0.78, weight: .medium)).foregroundColor(t.text).widgetAccentable()
        let disc = ZStack {
            if round { Circle().fill(t.muted) }
            symbol
        }
        .frame(width: size, height: size)
        let word = Text(c.str.get(s.shortKey)).font(geist(wide ? 14 : 11, .medium)).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.6)
        return Group {
            if wide {
                HStack(spacing: 10) { disc; word; Spacer(minLength: 0) }.padding(.leading, 14)
            } else {
                VStack(spacing: 6) {
                    disc
                    if label && h - size >= 20 { word.frame(width: w - 4) }
                }
            }
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
    }
}
