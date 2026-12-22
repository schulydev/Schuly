import XCTest
@testable import SchulyCore

final class BoundaryTests: XCTestCase {
    let cal = calendar()

    func testInstantsAreLessonEdgesAndMidnights() {
        let a = [lesson("a", "A", date(2026, 11, 6, 8, 0)), lesson("b", "B", date(2026, 11, 6, 9, 0))]
        let now = date(2026, 11, 6, 7, 0)
        let i = Boundaries.instants(agenda: a, now: now, horizon: 24 * 3600, calendar: cal)
        XCTAssertEqual(i, [date(2026, 11, 6, 8, 0), date(2026, 11, 6, 8, 45), date(2026, 11, 6, 9, 0), date(2026, 11, 6, 9, 45), date(2026, 11, 7, 0, 0)])
    }

    func testInstantsExcludeNowAndDuplicates() {
        let a = [lesson("a", "A", date(2026, 11, 6, 8, 0)), lesson("a2", "A", date(2026, 11, 6, 8, 0))]
        let i = Boundaries.instants(agenda: a, now: date(2026, 11, 6, 8, 0), horizon: 3600, calendar: cal)
        XCTAssertEqual(i, [date(2026, 11, 6, 8, 45)])
    }

    func testPlanReloadsAtLastEntryButBetween15MinAnd4h() {
        let now = date(2026, 11, 6, 7, 0)
        let a = [lesson("a", "A", date(2026, 11, 6, 8, 0)), lesson("b", "B", date(2026, 11, 6, 9, 0))]
        let p = Boundaries.plan(agenda: a, now: now, calendar: cal)
        XCTAssertEqual(p.entries.first, now)
        XCTAssertEqual(p.entries.count, 5)
        // Window 6 h: last boundary 09:45 is within 4 h of 07:00? no, 2h45: reload there.
        XCTAssertEqual(p.reload, date(2026, 11, 6, 9, 45))
    }

    func testPlanWithoutLessonsReloadsIn4HoursAndKeepsMidnightInside() {
        let now = date(2026, 11, 6, 22, 0)
        let p = Boundaries.plan(agenda: [], now: now, calendar: cal)
        XCTAssertEqual(p.entries, [now, date(2026, 11, 7)])
        XCTAssertEqual(p.reload, date(2026, 11, 7))
    }

    func testPlanReloadNeverSoonerThan15Minutes() {
        let now = date(2026, 11, 6, 7, 55)
        let p = Boundaries.plan(agenda: [lesson("a", "A", date(2026, 11, 6, 8, 0), minutes: 1)], now: now, calendar: cal)
        XCTAssertEqual(p.reload, now.addingTimeInterval(15 * 60))
    }

    func testPlanReloadCapped() {
        let now = date(2026, 11, 6, 9, 0)
        let a = [lesson("a", "A", date(2026, 11, 6, 14, 0))]
        let p = Boundaries.plan(agenda: a, now: now, calendar: cal)
        XCTAssertEqual(p.reload, now.addingTimeInterval(4 * 3600))
    }

    func testTicksOnlyInsideLessons() {
        let a = [lesson("a", "A", date(2026, 11, 6, 8, 0))]
        let i = Boundaries.instants(agenda: a, now: date(2026, 11, 6, 7, 0), horizon: 3 * 3600, tick: 15 * 60, calendar: cal)
        XCTAssertEqual(i, [date(2026, 11, 6, 8, 0), date(2026, 11, 6, 8, 15), date(2026, 11, 6, 8, 30), date(2026, 11, 6, 8, 45)])
    }

    func testDayPlan() {
        let p = Boundaries.dayPlan(now: date(2026, 11, 6, 22), calendar: cal)
        XCTAssertEqual(p.entries, [date(2026, 11, 6, 22), date(2026, 11, 7)])
    }

    func testDaylightSavingMidnightIsLocal() {
        // 24 Oct evening: the next midnight is 25 Oct 00:00 local (UTC+2), the one after is 26 Oct 00:00 (UTC+1).
        let i = Boundaries.instants(agenda: [], now: date(2026, 10, 24, 20), horizon: 40 * 3600, calendar: cal)
        XCTAssertEqual(i, [date(2026, 10, 25), date(2026, 10, 26)])
        XCTAssertEqual(i[1].timeIntervalSince(i[0]), 25 * 3600)
    }
}

final class GradesModelTests: XCTestCase {
    func testTones() {
        XCTAssertEqual(Tone.of(3.9), .bad)
        XCTAssertEqual(Tone.of(4.0), .warn)
        XCTAssertEqual(Tone.of(4.4), .warn)
        XCTAssertEqual(Tone.of(4.5), .neutral)
        XCTAssertEqual(Tone.of(4.9), .neutral)
        XCTAssertEqual(Tone.of(5.0), .good)
        XCTAssertEqual(Tone.of(6.0), .good)
    }

    func testScaleDefaultsToThreeToSix() {
        let s = GradeScale(lowest: 3.5)
        XCTAssertEqual(s.low, 3)
        XCTAssertEqual(s.position(3), 0)
        XCTAssertEqual(s.position(6), 1)
        XCTAssertEqual(s.position(4), 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(GradeScale(lowest: nil).low, 3)
        XCTAssertEqual(GradeScale(lowest: 3.0).low, 3)
    }

    func testScaleLowersToFloorOfLowestGrade() {
        XCTAssertEqual(GradeScale(lowest: 2.5).low, 2)
        XCTAssertEqual(GradeScale(lowest: 2.0).low, 2)
        XCTAssertEqual(GradeScale(lowest: 1.2).low, 1)
        XCTAssertEqual(GradeScale(lowest: 0.5).low, 1)
        XCTAssertEqual(GradeScale(lowest: 1.0).position(1.0), 0)
    }

    func testPositionClamps() {
        let s = GradeScale(lowest: nil)
        XCTAssertEqual(s.position(1), 0)
        XCTAssertEqual(s.position(7), 1)
    }

    func testDotRadius() {
        XCTAssertEqual(GradeMath.dotRadius(weight: 1), 5.5, accuracy: 0.0001)
        XCTAssertEqual(GradeMath.dotRadius(weight: 0.1), 3.8, accuracy: 0.0001)      // 5.5*sqrt(0.4)=3.48 -> 3.8
        XCTAssertEqual(GradeMath.dotRadius(weight: 2.5), 8, accuracy: 0.0001)
        XCTAssertEqual(GradeMath.dotRadius(weight: 9), 8, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(GradeMath.dotRadius(weight: 9), 8)
    }

    func testFormat() {
        XCTAssertEqual(GradeMath.format(5), "5.0")
        XCTAssertEqual(GradeMath.format(4.5), "4.5")
    }

    func testModelFromSample() {
        let g = Grades(label: "S1", average: 4.8, trend: [4.5, 4.7, 4.8], subjects: [
            SubjectGrades(name: "Mathe", grade: 4.0, exact: 3.9, dots: [GradeDot(s: 2.5, w: 1), GradeDot(s: 4.5, w: 1)]),
            SubjectGrades(name: "Leer", grade: nil, exact: nil, dots: []),
        ], newest: [NewGrade(title: "T", subject: "Mathe", score: 3.5), NewGrade(title: "U", subject: "Mathe", score: 5.0),
                    NewGrade(title: "V", subject: "Mathe", score: 4.5), NewGrade(title: "W", subject: "Mathe", score: 6)])
        let m = GradesModel(g)
        XCTAssertEqual(m.scale.low, 2)
        XCTAssertEqual(m.averageText, "4.8")
        XCTAssertEqual(m.rows[0].tickPosition!, m.scale.position(3.9), accuracy: 0.0001)
        XCTAssertEqual(m.rows[0].dots.map { $0.tone }, [.bad, .neutral])
        XCTAssertNil(m.rows[1].tickPosition)
        XCTAssertEqual(m.pills.count, 4)
        XCTAssertEqual(m.pills.map { $0.tone }, [.bad, .good, .neutral, .good])
        XCTAssertEqual(m.pills[0].text, "3.5")
        XCTAssertTrue(m.hasGrades)
    }

    func testEmptyGrades() {
        let m = GradesModel(.empty)
        XCTAssertFalse(m.hasGrades)
        XCTAssertNil(m.averageText)
        XCTAssertEqual(m.sparkline, [])
    }

    func testSparklineNormalisation() {
        XCTAssertEqual(GradesModel.normalise([4.5]), [])
        let up = GradesModel.normalise([4.0, 5.0])
        XCTAssertEqual(up, [0, 1])
        let flat = GradesModel.normalise([4.8, 4.8, 4.8])
        XCTAssertEqual(flat, [0.5, 0.5, 0.5])
        let small = GradesModel.normalise([4.8, 4.9])
        XCTAssertGreaterThan(small[0], 0.3)
        XCTAssertLessThan(small[1], 0.7)
    }
}

final class UpcomingModelTests: XCTestCase {
    let cal = calendar()

    func testNextTestWithDaysLeft() {
        var s = snap([])
        s.upcoming = [
            UpcomingEntry(type: .event, title: "Sporttag", start: date(2026, 11, 8, 8)),
            UpcomingEntry(type: .test, title: "Mathe", start: date(2026, 11, 10, 9), end: date(2026, 11, 10, 9, 45)),
        ]
        let m = UpcomingModel(snapshot: s, now: date(2026, 11, 6, 12), calendar: cal)
        XCTAssertEqual(m.items.map { $0.title }, ["Sporttag", "Mathe"])
        XCTAssertEqual(m.nextTest?.title, "Mathe")
        XCTAssertEqual(m.nextTest?.daysLeft, 4)
        XCTAssertEqual(m.items[0].daysLeft, 2)
    }

    func testDaysLeftCountsCalendarDaysNotHours() {
        var s = snap([])
        s.upcoming = [UpcomingEntry(type: .test, title: "T", start: date(2026, 11, 7, 8))]
        let m = UpcomingModel(snapshot: s, now: date(2026, 11, 6, 22), calendar: cal)
        XCTAssertEqual(m.nextTest?.daysLeft, 1)
    }

    func testPassedAndOldEntriesDropOut() {
        var s = snap([])
        s.upcoming = [
            UpcomingEntry(type: .test, title: "Gestern", start: date(2026, 11, 5, 9)),
            UpcomingEntry(type: .test, title: "Heute frueh", start: date(2026, 11, 6, 8)),
            UpcomingEntry(type: .test, title: "Heute spaet", start: date(2026, 11, 6, 15)),
            UpcomingEntry(type: .holiday, title: "Vorbei", start: date(2026, 11, 1), end: date(2026, 11, 6)),
        ]
        let m = UpcomingModel(snapshot: s, now: date(2026, 11, 6, 12), calendar: cal)
        XCTAssertEqual(m.items.map { $0.title }, ["Heute spaet"])
        XCTAssertEqual(m.items[0].daysLeft, 0)
    }

    func testRunningHolidayShowsTodayInTile() {
        var s = snap([])
        s.upcoming = [UpcomingEntry(type: .holiday, title: "Ferien", start: date(2026, 11, 2), end: date(2026, 11, 14))]
        let now = date(2026, 11, 6, 12)
        let m = UpcomingModel(snapshot: s, now: now, calendar: cal)
        XCTAssertEqual(m.items.count, 1)
        XCTAssertEqual(m.items[0].tileDate, now)
        XCTAssertEqual(m.items[0].daysLeft, 0)
    }

    func testAgendaEntriesAreMergedWithoutDuplicates() {
        var s = snap([AgendaEntry(id: "t", type: .test, title: "Mathe", start: date(2026, 11, 6, 15), end: nil),
                      AgendaEntry(id: "l", type: .lesson, title: "Lektion", start: date(2026, 11, 6, 16))])
        s.upcoming = [UpcomingEntry(type: .test, title: "Mathe", start: date(2026, 11, 6, 15)),
                      UpcomingEntry(type: .test, title: "Bio", start: date(2026, 11, 9, 9))]
        let m = UpcomingModel(snapshot: s, now: date(2026, 11, 6, 12), calendar: cal)
        XCTAssertEqual(m.items.map { $0.title }, ["Mathe", "Bio"])
    }

    func testLimitAndEmpty() {
        var s = snap([])
        XCTAssertTrue(UpcomingModel(snapshot: s, now: date(2026, 11, 6), calendar: cal).items.isEmpty)
        s.upcoming = (1...9).map { UpcomingEntry(type: .event, title: "E\($0)", start: date(2026, 11, 7 + $0)) }
        XCTAssertEqual(UpcomingModel(snapshot: s, now: date(2026, 11, 6), calendar: cal).items.count, 6)
    }
}

final class SnapshotTests: XCTestCase {
    func testFixtureDecodes() throws {
        let data = try Data(contentsOf: fixtureURL())
        let s = Snapshot.parse(data: data)
        XCTAssertEqual(s.state, .ready)
        XCTAssertEqual(s.locale, "en")
        XCTAssertEqual(s.student, Student(name: "Mia Muster", school: "BBB Baden"))
        XCTAssertEqual(s.caps, Caps(studentId: true, absences: false))
        XCTAssertEqual(s.accent, Accent.fallback)
        // 9 entries in the file, one with an unknown type is dropped.
        XCTAssertEqual(s.agenda.count, 8)
        XCTAssertEqual(s.agenda.first?.title, "Mathematik")
        XCTAssertEqual(s.agenda.first?.start, date(2026, 11, 6, 8, 0))
        XCTAssertEqual(s.agenda.first?.effectiveEnd, date(2026, 11, 6, 8, 45))
        XCTAssertEqual(s.grades.average, 4.8)
        XCTAssertEqual(s.grades.subjects.count, 3)
        XCTAssertNil(s.grades.subjects[2].grade)
        XCTAssertEqual(s.grades.newest[1].date, nil)
        XCTAssertEqual(s.upcoming.count, 3)
        XCTAssertEqual(s.strings["daysLeftN"], "in {n} days")
    }

    func testFixtureDrivesTheDayModel() throws {
        let s = Snapshot.parse(data: try Data(contentsOf: fixtureURL()))
        let cal = calendar()
        let running = DayModel.make(snapshot: s, now: date(2026, 11, 6, 10, 10), calendar: cal)
        XCTAssertEqual(running.mode, .running)
        XCTAssertEqual(running.focus?.title, "Englisch")
        XCTAssertEqual(running.focus?.testName, "Vokabeltest")
        XCTAssertEqual(running.focus?.type, .test)
        XCTAssertNil(s.agenda.first?.testName)
        var attached = false
        for r in running.rows { if case .lesson(let l, _) = r, l.id == "t0" { attached = l.type == .test } }
        XCTAssertTrue(attached)
        let after = DayModel.make(snapshot: s, now: date(2026, 11, 6, 14, 0), calendar: cal)
        XCTAssertEqual(after.mode, .nextDay)
        XCTAssertEqual(after.day, date(2026, 11, 9))
        let holiday = DayModel.make(snapshot: s, now: date(2026, 11, 24, 10), calendar: cal)
        XCTAssertEqual(holiday.mode, .holiday)
        XCTAssertEqual(holiday.holidayLastDay, date(2026, 11, 27))
        XCTAssertEqual(holiday.holidayTitle, "Herbstferien")
    }

    func testMissingOptionalFieldsAreTolerated() {
        let s = Snapshot.parse(#"{"v":1,"state":"ready"}"#)
        XCTAssertEqual(s.state, .ready)
        XCTAssertEqual(s.locale, "en")
        XCTAssertTrue(s.agenda.isEmpty)
        XCTAssertEqual(s.caps, Caps())
        XCTAssertNil(s.student)
        XCTAssertEqual(s.accent, .fallback)
        XCTAssertEqual(s.grades, .empty)
    }

    func testBrokenPartsDoNotKillTheRest() {
        let json = #"{"v":1,"state":"ready","agenda":[{"type":"lesson"},{"id":"a","type":"lesson","title":"X","start":1000}],"grades":{"average":"x","subjects":[{"grade":1}]},"student":{"school":"S"}}"#
        let s = Snapshot.parse(json)
        XCTAssertEqual(s.agenda.count, 1)
        XCTAssertNil(s.grades.average)
        XCTAssertEqual(s.grades.subjects.count, 0)
        XCTAssertNil(s.student)
    }

    func testUnknownVersionStateAndGarbageAreSignedOut() {
        XCTAssertEqual(Snapshot.parse(#"{"v":2,"state":"ready"}"#).state, .signedOut)
        XCTAssertEqual(Snapshot.parse(#"{"state":"ready"}"#).state, .signedOut)
        XCTAssertEqual(Snapshot.parse(#"{"v":1,"state":"signedOut"}"#).state, .signedOut)
        XCTAssertEqual(Snapshot.parse(#"{"v":1,"state":"weird"}"#).state, .signedOut)
        XCTAssertEqual(Snapshot.parse("not json").state, .signedOut)
        XCTAssertEqual(Snapshot.parse(nil).state, .signedOut)
        XCTAssertFalse(Snapshot.parse(nil).isReady)
    }

    func testMissingSuiteGivesSignedOut() {
        XCTAssertEqual(Snapshot.load(suite: "group.test.schuly.none").state, .signedOut)
    }

    func testSampleSnapshotBuildsEveryLayout() {
        let cal = calendar()
        let now = date(2026, 11, 6, 9, 0)
        let s = Sample.snapshot(now: now, calendar: cal)
        XCTAssertEqual(DayModel.make(snapshot: s, now: now, calendar: cal).mode, .running)
        XCTAssertTrue(GradesModel(s.grades).hasGrades)
        XCTAssertNotNil(UpcomingModel(snapshot: s, now: now, calendar: cal).nextTest)
    }

    func testASnapshotRunsOutAfterItsLastDay() {
        var s = Snapshot.signedOut
        XCTAssertFalse(s.ranOut(at: Date()))
        let now = Date()
        s.generated = now
        XCTAssertFalse(s.ranOut(at: now.addingTimeInterval(41 * 86_400)))
        XCTAssertTrue(s.ranOut(at: now.addingTimeInterval(43 * 86_400)))
    }
}
