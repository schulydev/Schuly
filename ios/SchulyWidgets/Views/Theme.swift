import SwiftUI
import WidgetKit

// Colour and type tokens of the app, flat and without decoration.

extension Color {
    init(hex: String) {
        var h = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        if h.count == 3 { h = h.map { "\($0)\($0)" }.joined() }
        var v: UInt64 = 0
        Scanner(string: h).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
}

/// The look a widget was configured with: a forced light or dark scheme, and the accent as the background.
struct Look: Equatable {
    var theme: ThemeMode = .system
    var filled = false
}

private struct LookKey: EnvironmentKey { static let defaultValue = Look() }

extension EnvironmentValues {
    var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

extension View {
    /// Hands the configured look to Themed and the page background below.
    func look(_ o: WidgetOptions) -> some View { environment(\.look, Look(theme: o.theme, filled: o.filled)) }
}

extension ColorScheme {
    func applying(_ mode: ThemeMode) -> ColorScheme {
        switch mode {
        case .system: return self
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct Theme {
    let dark: Bool
    let filled: Bool
    /// The accent colour itself; `accent` is what draws on the page, which on an accent background is the ink.
    let base: Color

    init(_ scheme: ColorScheme, _ accent: Accent, look: Look = Look()) {
        dark = scheme.applying(look.theme) == .dark
        filled = look.filled
        base = Color(hex: dark ? accent.dark : accent.light)
    }

    private func pick(_ light: String, _ darkHex: String) -> Color { Color(hex: dark ? darkHex : light) }

    /// Text on the accent: dark on the bright dark mode accent, white on the deeper light mode one.
    private var ink: Color { dark ? Color(hex: "#07080A") : Color.white }
    /// One colour for everything on the accent, so nothing relies on a tone that would not read on it.
    private func tinted(_ normal: Color) -> Color { filled ? ink : normal }

    var accent: Color { tinted(base) }
    var page: Color { filled ? base : pick("#FFFFFF", "#07080A") }
    var card: Color { filled ? base : pick("#FFFFFF", "#111216") }
    var muted: Color { filled ? ink.opacity(0.16) : pick("#F1F2F4", "#1C1E24") }
    var text: Color { filled ? ink : pick("#111216", "#F1F2F4") }
    var secondary: Color { filled ? ink.opacity(0.72) : pick("#6B7280", "#9CA1AB") }
    var hairline: Color { filled ? ink.opacity(0.22) : (dark ? Color.white.opacity(0.08) : Color(hex: "#E5E5E5")) }
    var good: Color { tinted(pick("#00884B", "#4ADE80")) }
    var warn: Color { tinted(pick("#B77610", "#FBBF24")) }
    var bad: Color { tinted(pick("#DE2024", "#F87171")) }
    var test: Color { tinted(pick("#DE2024", "#F87171")) }
    var event: Color { tinted(pick("#8254C4", "#A98BDF")) }
    var holiday: Color { tinted(pick("#B77610", "#FBBF24")) }
    var idCardTop: Color { filled ? base : pick("#F7F7F7", "#1D2027") }
    var idCardBottom: Color { filled ? base : pick("#EAEAEA", "#0E0F13") }
    var idCardBorder: Color { filled ? ink.opacity(0.28) : (dark ? Color.white.opacity(0.15) : Color(hex: "#D4D4D4")) }
    /// Text on a filled tone pill.
    var onTone: Color { filled ? base : (dark ? Color(hex: "#07080A") : Color.white) }
    /// The card that inverts the page: light on dark, dark on light.
    var inverseCard: Color { dark ? Color(hex: "#F1F2F4") : Color(hex: "#111216") }
    var onInverse: Color { dark ? Color(hex: "#111216") : Color(hex: "#F1F2F4") }
    var onInverseSecondary: Color { dark ? Color(hex: "#6B7280") : Color(hex: "#9CA1AB") }

    func tone(_ t: Tone) -> Color {
        switch t {
        case .bad: return bad
        case .warn: return warn
        case .good: return good
        case .neutral: return secondary
        }
    }

    func entry(_ type: EntryType) -> Color {
        switch type {
        case .test: return test
        case .event: return event
        case .holiday: return holiday
        case .lesson: return accent
        }
    }
}

enum GeistWeight {
    case regular, medium, semibold, bold
    var name: String {
        switch self {
        case .regular: return "Geist-Regular"
        case .medium: return "Geist-Medium"
        case .semibold: return "Geist-SemiBold"
        case .bold: return "Geist-Bold"
        }
    }
    var system: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }
}

/// Geist when the bundle carries it; an unknown family name falls back to the system font by itself.
func geist(_ size: CGFloat, _ weight: GeistWeight = .regular) -> Font {
    .custom(weight.name, fixedSize: size)
}

extension Text {
    /// Big tight numbers: negative letter spacing in proportion to the size.
    func tight(_ size: CGFloat, _ weight: GeistWeight = .semibold) -> Text {
        self.font(geist(size, weight)).tracking(-size * 0.04)
    }
}

/// Hands the theme (scheme + snapshot accent) to a content closure.
struct Themed<Content: View>: View {
    let accent: Accent
    let content: (Theme) -> Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look

    init(_ accent: Accent, @ViewBuilder content: @escaping (Theme) -> Content) {
        self.accent = accent
        self.content = content
    }

    var body: some View { content(Theme(scheme, accent, look: look)).environment(\.colorScheme, scheme.applying(look.theme)) }
}

/// containerBackground in the page colour (or a given one).
struct PageBackground: ViewModifier {
    let accent: Accent
    var inverse = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let t = Theme(scheme, accent, look: look)
        return content.containerBackground(for: .widget) { inverse ? t.inverseCard : t.page }
    }
}

extension View {
    func pageBackground(_ accent: Accent, inverse: Bool = false) -> some View { modifier(PageBackground(accent: accent, inverse: inverse)) }
}

/// What a view needs from the snapshot at the entry date.
struct Ctx {
    let snapshot: Snapshot
    let now: Date
    let options: WidgetOptions
    let cal = Calendar.current
    var str: Strings { Strings(snapshot.strings, locale: snapshot.locale) }
    var fmt: Fmt { Fmt(calendar: cal, localeId: snapshot.locale) }
    var day: DayModel { DayModel.make(snapshot: snapshot, now: now, calendar: cal) }

    /// What to say when nothing was found: the text for [key], or to open the app once the saved days have run out.
    func nothing(_ key: String) -> String { str.get(snapshot.ranOut(at: now) ? "openSchuly" : key) }

    init(_ entry: SnapEntry) {
        snapshot = entry.snapshot
        now = entry.date
        options = entry.options
    }
}

struct SnapEntry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    var options = WidgetOptions()
}
