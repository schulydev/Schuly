import XCTest
@testable import SchulyCore

final class GridTests: XCTestCase {
    func testOneAndNone() {
        XCTAssertEqual(Grid.rows(1, width: 150, height: 150), [1])
        XCTAssertEqual(Grid.rows(0, width: 150, height: 150), [0])
    }

    func testWideStripKeepsOneRow() {
        XCTAssertEqual(Grid.rows(4, width: 300, height: 60), [4])
    }

    func testSquareSplitsInTwoRows() {
        XCTAssertEqual(Grid.rows(4, width: 150, height: 150), [2, 2])
        XCTAssertEqual(Grid.rows(3, width: 150, height: 150), [1, 2])
    }

    func testEveryCellIsPlaced() {
        for n in 1...8 { XCTAssertEqual(Grid.rows(n, width: 320, height: 150).reduce(0, +), n) }
    }
}

final class ShortcutTests: XCTestCase {
    func testPickFiltersWhatTheSchoolDoesNotOffer() {
        let caps = Caps(studentId: false, absences: false, documents: false)
        XCTAssertEqual(Shortcut.pick([.studentId, .reportAbsence, .documents, .grades], caps: caps, limit: 4), [.grades])
    }

    func testPickKeepsOrderDropsDuplicatesAndLimits() {
        let caps = Caps(studentId: true, absences: true, documents: true)
        XCTAssertEqual(Shortcut.pick([.home, .grades, .home, .documents, .timetable], caps: caps, limit: 3), [.home, .grades, .documents])
    }

    func testPickFallsBackToTheFirstOfferedOne() {
        XCTAssertEqual(Shortcut.pick([], caps: Caps(studentId: false), limit: 4), [.authenticator])
        XCTAssertEqual(Shortcut.pick([], caps: Caps(), limit: 4), [.studentId])
    }

    func testPaths() {
        XCTAssertEqual(Shortcut.documents.url.absoluteString, "schulywidget://open/documents")
        XCTAssertEqual(Shortcut.allCases.count, 8)
    }
}

final class WeekModelTests: XCTestCase {
    let cal = calendar()

    func testMondayFirstFiveDays() {
        // Tuesday 22 Dec 2026
        let a = [lesson("a", "Mathe", date(2026, 12, 22, 8, 0)), lesson("b", "Deutsch", date(2026, 12, 23, 9, 30))]
        let w = WeekModel.make(agenda: a, now: date(2026, 12, 22, 7, 0), calendar: cal)
        XCTAssertEqual(w.days.count, 5)
        XCTAssertEqual(w.days[0], date(2026, 12, 21))
        XCTAssertEqual(w.blocks[1].count, 1)
        XCTAssertEqual(w.blocks[2].count, 1)
        XCTAssertEqual(w.from, 8)
        XCTAssertEqual(w.to, 11)
    }

    func testWeekendOnlyWithLessons() {
        let a = [lesson("a", "Mathe", date(2026, 12, 22, 8, 0)), lesson("s", "Kurs", date(2026, 12, 26, 9, 0))]
        let w = WeekModel.make(agenda: a, now: date(2026, 12, 22, 7, 0), calendar: cal)
        XCTAssertEqual(w.days.count, 6)
    }

    func testStaysInTheWeekUntilItsLastLessonIsOver() {
        let a = [lesson("a", "Mathe", date(2026, 12, 25, 8, 0)), lesson("n", "Next", date(2026, 12, 29, 8, 0))]
        XCTAssertEqual(WeekModel.make(agenda: a, now: date(2026, 12, 25, 7, 0), calendar: cal).days[0], date(2026, 12, 21))
        XCTAssertEqual(WeekModel.make(agenda: a, now: date(2026, 12, 25, 9, 0), calendar: cal).days[0], date(2026, 12, 28))
    }

    func testSundayBelongsToTheWeekBefore() {
        let w = WeekModel.make(agenda: [], now: date(2026, 12, 27, 12, 0), calendar: cal)
        XCTAssertEqual(w.days[0], date(2026, 12, 21))
        XCTAssertEqual(w.from, 8)
        XCTAssertEqual(w.to, 17)
    }

    func testOverlappingSlotsShareTheColumn() {
        let a = lesson("a", "A", date(2026, 12, 22, 8, 0), minutes: 90)
        let b = lesson("b", "B", date(2026, 12, 22, 8, 30), minutes: 45)
        let c = lesson("c", "C", date(2026, 12, 22, 10, 0))
        let out = WeekModel.lanes([a, b, c])
        XCTAssertEqual(out.map { $0.lanes }, [2, 2, 1])
        XCTAssertEqual(out.map { $0.lane }, [0, 1, 0])
    }

    func testAFreedLaneIsReused() {
        let a = lesson("a", "A", date(2026, 12, 22, 8, 0), minutes: 90)
        let b = lesson("b", "B", date(2026, 12, 22, 8, 30), minutes: 30)
        let c = lesson("c", "C", date(2026, 12, 22, 9, 10), minutes: 30)
        XCTAssertEqual(WeekModel.lanes([a, b, c]).map { $0.lane }, [0, 1, 1])
    }
}

final class OptionFilterTests: XCTestCase {
    let cal = calendar()

    func testUpcomingKindsCanBeSwitchedOff() {
        var s = snap([])
        let now = date(2026, 12, 22, 7, 0)
        s.upcoming = [
            UpcomingEntry(type: .test, title: "T", start: date(2026, 12, 23, 8, 0)),
            UpcomingEntry(type: .event, title: "E", start: date(2026, 12, 24, 8, 0)),
            UpcomingEntry(type: .holiday, title: "H", start: date(2026, 12, 25), end: date(2027, 1, 3)),
        ]
        func titles(_ t: Bool, _ e: Bool, _ h: Bool) -> [String] { UpcomingModel(snapshot: s, now: now, calendar: cal, tests: t, events: e, holidays: h).items.map { $0.title } }
        XCTAssertEqual(titles(true, true, true), ["T", "E", "H"])
        XCTAssertEqual(titles(false, true, true), ["E", "H"])
        XCTAssertEqual(titles(true, false, false), ["T"])
        XCTAssertEqual(titles(false, false, false), [])
    }

    func testFilteredKindsDoNotUseUpTheLimit() {
        var s = snap([])
        s.upcoming = (1...8).map { UpcomingEntry(type: .event, title: "E\($0)", start: date(2026, 12, 22 + $0, 8, 0)) }
            + [UpcomingEntry(type: .test, title: "T", start: date(2027, 1, 20, 8, 0))]
        let m = UpcomingModel(snapshot: s, now: date(2026, 12, 22, 7, 0), calendar: cal, limit: 3, events: false)
        XCTAssertEqual(m.items.map { $0.title }, ["T"])
    }

    func testDocumentsCapDefaultsToFalse() {
        let json = #"{"v":1,"state":"ready","caps":{"studentId":true}}"#
        XCTAssertFalse(Snapshot.parse(json).caps.documents)
        let on = #"{"v":1,"state":"ready","caps":{"documents":true}}"#
        XCTAssertTrue(Snapshot.parse(on).caps.documents)
    }

    func testAllNewestGradesStayAvailable() {
        var g = Sample.snapshot().grades
        g.newest = (1...8).map { NewGrade(title: "N\($0)", subject: "S", score: 4.5) }
        XCTAssertEqual(GradesModel(g).pills.count, 8)
    }

    func testDecimalsAndSubjectChoice() {
        let m = GradesModel(Sample.snapshot().grades)
        XCTAssertEqual(m.averageText(decimals: 1), "4.8")
        XCTAssertEqual(m.averageText(decimals: 2), "4.80")
        XCTAssertEqual(m.row(named: "Deutsch")?.name, "Deutsch")
        XCTAssertEqual(m.row(named: "Gone")?.name, "Mathematik")
        XCTAssertEqual(m.row(named: nil)?.name, "Mathematik")
    }
}
