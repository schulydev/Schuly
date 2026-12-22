import SwiftUI
import WidgetKit

/// The app's card face as a shortcut to the student ID page. Never shows the QR code or the card's content.
struct StudentIdView: View {
    let entry: SnapEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let c = Ctx(entry)
        if c.snapshot.isReady && c.snapshot.caps.studentId {
            Themed(c.snapshot.accent) { t in
                ZStack {
                    IdCardFace(theme: t)
                    if family == .systemSmall { small(c, t) } else { medium(c, t) }
                }
                .padding(8)
            }
            .pageBackground(c.snapshot.accent)
            .widgetURL(DeepLink.studentId)
        } else {
            OpenSchulyView(snapshot: c.snapshot)
        }
    }

    private func label(_ c: Ctx, _ t: Theme) -> some View {
        Text(c.str.get("studentId").uppercased()).font(geist(10, .semibold)).tracking(1.2)
            .foregroundColor(t.secondary).lineLimit(1).minimumScaleFactor(0.6)
    }

    private func small(_ c: Ctx, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            label(c, t)
            Spacer(minLength: 0)
            Text(c.snapshot.student?.name ?? "Schuly").tight(20).foregroundColor(t.text).lineLimit(2).minimumScaleFactor(0.7)
            if let s = c.snapshot.student?.school { Text(s).font(geist(11)).foregroundColor(t.secondary).lineLimit(1) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ c: Ctx, _ t: Theme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                label(c, t)
                Spacer()
                Text(SchoolYear.label(c.snapshot.generated ?? c.now, calendar: c.cal)).font(geist(11, .medium)).foregroundColor(t.secondary)
            }
            Spacer(minLength: 0)
            Text(c.snapshot.student?.name ?? "Schuly").tight(30).foregroundColor(t.text).lineLimit(1).minimumScaleFactor(0.6)
            if let s = c.snapshot.student?.school { Text(s).font(geist(14)).foregroundColor(t.secondary).lineLimit(1) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Diagonal gradient, a hairline border and a soft accent glow in the top right corner, corner radius 20.
struct IdCardFace: View {
    let theme: Theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        shape.fill(LinearGradient(colors: [theme.idCardTop, theme.idCardBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .topTrailing) {
                Ellipse()
                    .fill(RadialGradient(colors: [theme.accent.opacity(0.16), theme.accent.opacity(0)], center: .center, startRadius: 0, endRadius: 150))
                    .frame(width: 300, height: 260)
                    .offset(x: 90, y: -110)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(theme.idCardBorder, lineWidth: 1))
    }
}
