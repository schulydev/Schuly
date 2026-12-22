import Foundation

/// Sample data for the widget gallery and placeholders. Built around `now` so every layout has something to show.
public enum Sample {
    public static func snapshot(now: Date = Date(), calendar cal: Calendar = .current, localeId: String = "en") -> Snapshot {
        let day = cal.startOfDay(for: now)
        func at(_ dayOffset: Int, _ h: Int, _ m: Int) -> Date {
            let d = cal.date(byAdding: .day, value: dayOffset, to: day)!
            return cal.date(bySettingHour: h, minute: m, second: 0, of: d)!
        }
        var agenda: [AgendaEntry] = []
        let plan: [(String, String, Int, Int, Int, Int)] = [
            ("Mathematik", "B204", 8, 0, 8, 45), ("Deutsch", "B112", 8, 50, 9, 35), ("Englisch", "A301", 10, 0, 10, 45),
            ("Informatik", "C007", 10, 50, 11, 35), ("Geschichte", "B204", 13, 30, 14, 15), ("Sport", "Halle", 14, 20, 15, 5),
        ]
        for off in 0..<3 {
            for (i, p) in plan.enumerated() {
                agenda.append(AgendaEntry(id: "s\(off)-\(i)", type: (off == 1 && i == 0) ? .test : .lesson, title: (off == 1 && i == 0) ? "Test Mathematik" : p.0, place: p.1, teacher: "Muster Max", start: at(off, p.2, p.3), end: at(off, p.4, p.5)))
            }
        }
        let upcoming = [
            UpcomingEntry(type: .test, title: "Test Mathematik", place: "B204", start: at(1, 8, 0)),
            UpcomingEntry(type: .event, title: "Sporttag", start: at(5, 8, 0), end: at(5, 16, 0)),
            UpcomingEntry(type: .holiday, title: "Herbstferien", start: at(12, 0, 0), end: at(26, 0, 0)),
        ]
        let grades = Grades(
            label: "Semester 1",
            average: 4.8,
            trend: [4.4, 4.5, 4.7, 4.6, 4.8],
            subjects: [
                SubjectGrades(name: "Mathematik", grade: 4.0, exact: 3.9, dots: [GradeDot(s: 3.5, w: 1), GradeDot(s: 4.5, w: 1.5)]),
                SubjectGrades(name: "Englisch", grade: 4.5, exact: 4.6, dots: [GradeDot(s: 4.5, w: 1), GradeDot(s: 4.5, w: 0.5)]),
                SubjectGrades(name: "Deutsch", grade: 5.0, exact: 5.1, dots: [GradeDot(s: 5.5, w: 1), GradeDot(s: 4.5, w: 1)]),
                SubjectGrades(name: "Informatik", grade: 5.5, exact: 5.6, dots: [GradeDot(s: 6, w: 2), GradeDot(s: 5, w: 1)]),
            ],
            newest: [
                NewGrade(title: "Test 2", subject: "Mathematik", score: 4.5, date: at(-2, 8, 0)),
                NewGrade(title: "Vortrag", subject: "Deutsch", score: 5.5, date: at(-5, 8, 0)),
                NewGrade(title: "Test 1", subject: "Informatik", score: 3.5, date: at(-9, 8, 0)),
            ])
        return Snapshot(
            state: .ready, generated: now, locale: localeId, accent: .fallback, student: Student(name: "Mia Muster", school: "BBB Baden"),
            caps: Caps(), agenda: agenda, grades: grades, upcoming: upcoming, strings: [:])
    }
}
