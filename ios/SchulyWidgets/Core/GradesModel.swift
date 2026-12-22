import Foundation

public enum Tone: Equatable {
    case bad, warn, neutral, good

    /// Below 4 bad, below 4.5 warn, 5 and up good, else neutral.
    public static func of(_ grade: Double) -> Tone {
        if grade < 4 { return .bad }
        if grade < 4.5 { return .warn }
        if grade >= 5 { return .good }
        return .neutral
    }
}

/// The shared grade line: 3 to 6, lower when a grade is lower (floor of the lowest grade, at least 1).
public struct GradeScale: Equatable {
    public let low: Double
    public let high: Double = 6

    public init(lowest: Double?) {
        if let l = lowest, l < 3 { low = max(1, floor(l)) } else { low = 3 }
    }

    /// 0 at the low end, 1 at 6.
    public func position(_ grade: Double) -> Double { min(1, max(0, (grade - low) / (high - low))) }
    public var fourPosition: Double { position(4) }
}

public enum GradeMath {
    /// 5.5 * sqrt(clamp(w, 0.4, 2.5)), kept between 3.8 and 8 points.
    public static func dotRadius(weight: Double) -> Double {
        let w = min(2.5, max(0.4, weight))
        return min(8, max(3.8, 5.5 * w.squareRoot()))
    }

    /// One decimal, always a dot (Swiss grades).
    public static func format(_ v: Double) -> String { format(v, decimals: 1) }

    public static func format(_ v: Double, decimals: Int) -> String { String(format: decimals == 2 ? "%.2f" : "%.1f", locale: Locale(identifier: "en_US_POSIX"), v) }
}

public struct GradesModel: Equatable {
    public struct Dot: Equatable {
        public var position: Double
        public var radius: Double
        public var tone: Tone
    }

    public struct Row: Equatable {
        public var name: String
        public var grade: Double?
        /// The unrounded average of the subject (the rounded one when there is no other).
        public var exact: Double?
        public var tickPosition: Double?
        public var tone: Tone?
        public var dots: [Dot]
        public var count: Int
    }

    public struct Pill: Equatable {
        public var title: String
        public var subject: String
        public var text: String
        public var tone: Tone
        public var date: Date?
    }

    public var label: String?
    public var average: Double?
    public var averageText: String?
    public var scale: GradeScale
    public var rows: [Row]
    public var pills: [Pill]
    /// Trend normalised to 0...1 (1 is best). Needs two points.
    public var sparkline: [Double]
    public var hasGrades: Bool

    public init(_ g: Grades) {
        label = g.label
        average = g.average
        averageText = g.average.map(GradeMath.format)
        var lows: [Double] = []
        for s in g.subjects {
            lows.append(contentsOf: s.dots.map { $0.s })
            if let x = s.grade { lows.append(x) }
        }
        scale = GradeScale(lowest: lows.min())
        let sc = scale
        rows = g.subjects.map { s in
            let tick = s.exact ?? s.grade
            return Row(
                name: s.name, grade: s.grade ?? s.exact, exact: tick, tickPosition: tick.map { sc.position($0) },
                tone: (s.grade ?? s.exact).map { Tone.of($0) },
                dots: s.dots.map { Dot(position: sc.position($0.s), radius: GradeMath.dotRadius(weight: $0.w), tone: Tone.of($0.s)) },
                count: s.dots.count)
        }
        pills = g.newest.map { Pill(title: $0.title, subject: $0.subject, text: GradeMath.format($0.score), tone: Tone.of($0.score), date: $0.date) }
        sparkline = GradesModel.normalise(g.trend)
        hasGrades = g.average != nil || !g.subjects.isEmpty
    }

    public func averageText(decimals: Int) -> String? { average.map { GradeMath.format($0, decimals: decimals) } }

    /// The chosen subject, else the first one (the subject may have left the snapshot).
    public func row(named name: String?) -> Row? { rows.first { $0.name == name } ?? rows.first }

    static func normalise(_ t: [Double]) -> [Double] {
        guard t.count >= 2, let lo = t.min(), let hi = t.max() else { return [] }
        // A flat trend sits in the middle; a small one is not blown up to the full height.
        let span = min(5, max(hi - lo, 0.5))
        let mid = (hi + lo) / 2
        return t.map { min(1, max(0, 0.5 + ($0 - mid) / span)) }
    }
}
