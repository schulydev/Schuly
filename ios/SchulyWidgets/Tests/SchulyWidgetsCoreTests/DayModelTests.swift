import XCTest
@testable import SchulyCore

final class DayModelTests: XCTestCase {
    let cal = calendar()

    // Friday 6 Nov 2026 lessons: 08:00, 08:50, 10:00 (break 15 min before), 13:30 (long break 2h 15 min)
    var friday: [AgendaEntry] {
        [
            lesson("a", "Mathematik", date(2026, 11, 6, 8, 0)),
            lesson("b", "Deutsch", date(2026, 11, 6, 8, 50)),
            lesson("c", "Englisch", date(2026, 11, 6, 10, 0)),
            lesson("d", "Sport", date(2026, 11, 6, 13, 30)),
        ]
    }

    func testRunningWithProgressAndFollowing() {
        let m = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 8, 15), calendar: cal)
        XCTAssertEqual(m.mode, .running)
        XCTAssertEqual(m.focus?.id, "a")
        XCTAssertEqual(m.progress, 15.0 / 45.0, accuracy: 0.0001)
        XCTAssertEqual(m.minutesLeft, 30)
        XCTAssertEqual(m.following.map { $0.id }, ["b", "c", "d"])
        XCTAssertEqual(m.label, .today)
    }

    func testStartIsRunningEndIsNot() {
        let atStart = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 8, 0), calendar: cal)
        XCTAssertEqual(atStart.mode, .running)
        XCTAssertEqual(atStart.progress, 0, accuracy: 0.0001)
        let atEnd = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 8, 45), calendar: cal)
        XCTAssertEqual(atEnd.mode, .next)
        XCTAssertEqual(atEnd.focus?.id, "b")
        XCTAssertEqual(atEnd.minutesUntil, 5)
    }

    func testNextBeforeFirstLesson() {
        let m = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 6, 30), calendar: cal)
        XCTAssertEqual(m.mode, .next)
        XCTAssertEqual(m.focus?.id, "a")
        XCTAssertEqual(m.minutesUntil, 90)
    }

    func testLessonWithoutEndLasts45Minutes() {
        let s = snap([lesson("x", "Kunst", date(2026, 11, 6, 9, 0), minutes: nil)])
        XCTAssertEqual(DayModel.make(snapshot: s, now: date(2026, 11, 6, 9, 44), calendar: cal).mode, .running)
        XCTAssertNotEqual(DayModel.make(snapshot: s, now: date(2026, 11, 6, 9, 45), calendar: cal).mode, .running)
    }

    func testEventsAreNeverTheRunningLesson() {
        let ev = AgendaEntry(id: "e", type: .event, title: "Sporttag", start: date(2026, 11, 6, 8, 0), end: date(2026, 11, 6, 16, 0))
        let m = DayModel.make(snapshot: snap([ev]), now: date(2026, 11, 6, 8, 30), calendar: cal)
        XCTAssertEqual(m.mode, .empty)
    }

    func testATestIsANormalRunningSlot() {
        let t = AgendaEntry(id: "t", type: .test, title: "Test Mathe", start: date(2026, 11, 6, 8, 0), end: date(2026, 11, 6, 8, 45))
        let a = [t, lesson("b", "Deutsch", date(2026, 11, 6, 8, 50))]
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 6, 8, 30), calendar: cal)
        XCTAssertEqual(m.mode, .running)
        XCTAssertEqual(m.focus?.type, .test)
        XCTAssertEqual(m.following.map { $0.id }, ["b"])
        // A 5 minute gap between a test slot and a lesson is a break.
        XCTAssertEqual(m.rows.count, 3)
    }

    func testAfterLastLessonShowsNextSchoolDayOverTheWeekend() {
        var a = friday
        a.append(lesson("m1", "Mathematik", date(2026, 11, 9, 8, 0)))
        a.append(lesson("m2", "Deutsch", date(2026, 11, 9, 8, 50)))
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 6, 15, 0), calendar: cal)
        XCTAssertEqual(m.mode, .nextDay)
        XCTAssertEqual(m.focus?.id, "m1")
        XCTAssertEqual(m.day, date(2026, 11, 9))
        XCTAssertEqual(m.label, .weekday(date(2026, 11, 9)))
        XCTAssertEqual(m.following.map { $0.id }, ["m2"])
        XCTAssertEqual(Fmt(calendar: cal, localeId: "en").weekdayLong(m.day), "Monday")
    }

    func testNextDayIsTomorrowWhenLessonsFollowDirectly() {
        var a = friday
        a.append(lesson("s", "Samstag", date(2026, 11, 7, 9, 0)))
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 6, 15, 0), calendar: cal)
        XCTAssertEqual(m.mode, .nextDay)
        XCTAssertEqual(m.label, .tomorrow)
    }

    func testDoneWhenNothingLater() {
        let m = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 15, 0), calendar: cal)
        XCTAssertEqual(m.mode, .done)
        XCTAssertEqual(m.rows.count > 0, true)
    }

    func testEmptyWhenNothingAtAll() {
        XCTAssertEqual(DayModel.make(snapshot: snap([]), now: date(2026, 11, 6, 12), calendar: cal).mode, .empty)
    }

    func testHolidayToday() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Herbstferien", start: date(2026, 11, 2), end: date(2026, 11, 8))
        let a = [h, lesson("m1", "Mathematik", date(2026, 11, 9, 8, 0))]
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 5, 10), calendar: cal)
        XCTAssertEqual(m.mode, .holiday)
        XCTAssertEqual(m.holiday?.id, "h")
        // End is exclusive midnight of the 8th: the last day is the 7th.
        XCTAssertEqual(m.holidayLastDay, date(2026, 11, 7))
    }

    func testHolidayWithInclusiveEndKeepsThatDay() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 2), end: date(2026, 11, 6, 23, 59))
        let m = DayModel.make(snapshot: snap([h]), now: date(2026, 11, 3, 10), calendar: cal)
        XCTAssertEqual(m.mode, .holiday)
        XCTAssertEqual(m.holidayLastDay, date(2026, 11, 6))
    }

    func testHolidayAfterLastLessonWhenNothingAhead() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 6), end: date(2026, 11, 13))
        let m = DayModel.make(snapshot: snap(friday + [h]), now: date(2026, 11, 6, 15), calendar: cal)
        XCTAssertEqual(m.mode, .holiday)
    }

    func testHolidayDoesNotHideLessonsThatStillRun() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 6), end: date(2026, 11, 13))
        let m = DayModel.make(snapshot: snap(friday + [h]), now: date(2026, 11, 6, 9, 0), calendar: cal)
        XCTAssertEqual(m.mode, .running)
    }

    func testLessonAfterHolidayStartsNextDay() {
        // Today after the last lesson, a holiday starts tomorrow: the next school day is after it.
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 7), end: date(2026, 11, 14))
        let a = friday + [h, lesson("m", "Mathematik", date(2026, 11, 16, 8, 0))]
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 6, 15), calendar: cal)
        XCTAssertEqual(m.mode, .nextDay)
        XCTAssertEqual(m.day, date(2026, 11, 16))
    }

    func testTimeZoneMidnight() {
        // 23:30 in Zurich on Friday is still Friday there, but already Saturday in Auckland and still Friday in New York.
        let s = snap([lesson("z", "Spaet", date(2026, 11, 6, 23, 45)), lesson("n", "Montag", date(2026, 11, 9, 8, 0))])
        let now = date(2026, 11, 6, 23, 30)
        XCTAssertEqual(DayModel.make(snapshot: s, now: now, calendar: calendar("Europe/Zurich")).mode, .next)
        XCTAssertEqual(DayModel.make(snapshot: s, now: now, calendar: calendar("Europe/Zurich")).minutesUntil, 15)
        let auckland = DayModel.make(snapshot: s, now: now, calendar: calendar("Pacific/Auckland"))
        // Auckland's "today" is Saturday 7 Nov: both entries are in its past or future, the 23:45 lesson is still ahead.
        XCTAssertEqual(auckland.day, date(2026, 11, 7, tz: "Pacific/Auckland") )
        XCTAssertEqual(auckland.label, .today)
    }

    func testJustAfterMidnightIsANewDay() {
        let s = snap(friday + [lesson("m", "Mathematik", date(2026, 11, 9, 8, 0))])
        let m = DayModel.make(snapshot: s, now: date(2026, 11, 7, 0, 5), calendar: cal)
        XCTAssertEqual(m.mode, .nextDay)
        XCTAssertEqual(m.day, date(2026, 11, 9))
    }

    func testDaylightSavingDayLength() {
        // 25 Oct 2026 has 25 hours in Zurich; startOfDay and the next day still line up.
        let s = snap([lesson("m", "Mathematik", date(2026, 10, 26, 8, 0))])
        let m = DayModel.make(snapshot: s, now: date(2026, 10, 25, 23, 30), calendar: cal)
        XCTAssertEqual(m.mode, .nextDay)
        XCTAssertEqual(m.label, .tomorrow)
    }

    // MARK: rows

    func testBreakRowsOnlyBetween5And120Minutes() {
        let m = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 8, 15), calendar: cal)
        let gaps = m.rows.compactMap { r -> (Date, Date)? in if case .gap(let s, let e) = r { return (s, e) } else { return nil } }
        // 08:45-08:50 is a 5 minute gap (kept), 09:35-10:00 is 25 minutes (kept), 10:45-13:30 is 165 minutes (no break row).
        XCTAssertEqual(gaps.count, 2)
        XCTAssertEqual(gaps[0].0, date(2026, 11, 6, 8, 45))
        XCTAssertEqual(gaps[1].1, date(2026, 11, 6, 10, 0))
    }

    func testGapOfFourMinutesIsNoBreak() {
        let s = snap([lesson("a", "A", date(2026, 11, 6, 8, 0)), lesson("b", "B", date(2026, 11, 6, 8, 49))])
        let m = DayModel.make(snapshot: s, now: date(2026, 11, 6, 7, 0), calendar: cal)
        XCTAssertEqual(m.rows.count, 2)
    }

    func testGapOf120MinutesIsABreak() {
        let s = snap([lesson("a", "A", date(2026, 11, 6, 8, 0)), lesson("b", "B", date(2026, 11, 6, 10, 45))])
        let m = DayModel.make(snapshot: s, now: date(2026, 11, 6, 7, 0), calendar: cal)
        XCTAssertEqual(m.rows.count, 3)
    }

    func testRowStates() {
        let m = DayModel.make(snapshot: snap(friday), now: date(2026, 11, 6, 9, 0), calendar: cal)
        let states = m.rows.compactMap { r -> DayModel.LessonState? in if case .lesson(_, let s) = r { return s } else { return nil } }
        XCTAssertEqual(states, [.past, .running, .upcoming, .upcoming])
    }

    func testEventsAreMarkersAndIgnoredForBreakGaps() {
        let ev = AgendaEntry(id: "e", type: .event, title: "Aula", start: date(2026, 11, 6, 12, 0), end: date(2026, 11, 6, 13, 0))
        let m = DayModel.make(snapshot: snap(friday + [ev]), now: date(2026, 11, 6, 7, 0), calendar: cal)
        var markers: [String] = []
        var gaps = 0
        for r in m.rows {
            if case .marker(let e) = r { markers.append(e.id) }
            if case .gap = r { gaps += 1 }
        }
        XCTAssertEqual(markers, ["e"])
        XCTAssertEqual(gaps, 2)
    }

    func testHolidayCoveringTheDayIsAMarkerRow() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 5), end: date(2026, 11, 8))
        let m = DayModel.make(snapshot: snap(friday + [h]), now: date(2026, 11, 6, 7, 0), calendar: cal)
        if case .marker(let e)? = m.rows.first { XCTAssertEqual(e.id, "h") } else { XCTFail("holiday first") }
    }

    // MARK: strings and formats

    func testStringsFillAndFallback() {
        let s = Strings(["minLeft": "noch {n} Min."])
        XCTAssertEqual(s.minLeft(12), "noch 12 Min.")
        XCTAssertEqual(s.inMin(3), "in 3 min")
        XCTAssertEqual(s.until("09:15"), "until 09:15")
        XCTAssertEqual(s.daysLeft(0), "today")
        XCTAssertEqual(s.daysLeft(1), "tomorrow")
        XCTAssertEqual(s.daysLeft(4), "in 4 days")
        XCTAssertEqual(s.holidayUntil("7 Nov"), "until 7 Nov")
        XCTAssertEqual(Strings(["today": ""]).get("today"), "Today")
    }

    func testFormats() {
        let f = Fmt(calendar: cal, localeId: "en")
        XCTAssertEqual(f.time(date(2026, 11, 6, 8, 5)), "08:05")
        XCTAssertEqual(f.dayNumber(date(2026, 11, 6)), "6")
        XCTAssertEqual(f.isoDay(date(2026, 11, 6, 23, 59)), "2026-11-06")
        XCTAssertEqual(f.weekdayShort(date(2026, 11, 6)), "Fri")
        XCTAssertEqual(DeepLink.day("2026-11-06").absoluteString, "schulywidget://open/timetable?day=2026-11-06")
        XCTAssertEqual(DeepLink.studentId.absoluteString, "schulywidget://open/studentId")
    }
}

final class TestNameTests: XCTestCase {
    func testEmptyTestNameIsNilAndHolidayTitleFallsBack() {
        let s = Snapshot.parse(#"{"v":1,"state":"ready","agenda":[{"id":"a","type":"test","title":"Mathe","testName":"","start":1000},{"id":"b","type":"holiday","title":"","start":1000,"end":900000000}]}"#)
        XCTAssertNil(s.agenda.first { $0.id == "a" }?.testName)
        let m = DayModel.make(snapshot: s, now: Date(timeIntervalSince1970: 10000), calendar: calendar())
        XCTAssertEqual(m.mode, .holiday)
        XCTAssertNil(m.holidayTitle)
    }
}

final class RoundThreeTests: XCTestCase {
    let cal = calendar()

    func testDateFormats() {
        let en = Fmt(calendar: cal, localeId: "en")
        XCTAssertEqual(en.dateShort(date(2026, 11, 6)), "Fri, 6 Nov")
        XCTAssertEqual(en.dayMonth(date(2027, 1, 1)), "1 Jan")
        let de = Fmt(calendar: cal, localeId: "de")
        XCTAssertEqual(de.dayMonth(date(2027, 1, 1)), "1. Jan.")
        let d = de.dateShort(date(2026, 11, 6))
        XCTAssertTrue(d.hasPrefix("Fr, 6. Nov"), d)
    }

    func testLunchBreakRule() {
        XCTAssertTrue(DayModel.isLunch(start: date(2026, 11, 6, 11, 35), end: date(2026, 11, 6, 13, 30), calendar: cal))
        XCTAssertTrue(DayModel.isLunch(start: date(2026, 11, 6, 12, 0), end: date(2026, 11, 6, 12, 30), calendar: cal))
        XCTAssertFalse(DayModel.isLunch(start: date(2026, 11, 6, 12, 0), end: date(2026, 11, 6, 12, 29), calendar: cal))
        XCTAssertFalse(DayModel.isLunch(start: date(2026, 11, 6, 10, 45), end: date(2026, 11, 6, 12, 0), calendar: cal))
        XCTAssertFalse(DayModel.isLunch(start: date(2026, 11, 6, 12, 0), end: date(2026, 11, 6, 13, 31), calendar: cal))
    }

    func testStringsLunchAndGermanFallbacks() {
        XCTAssertEqual(Strings([:], locale: "en").get("lunchBreak"), "Lunch break")
        XCTAssertEqual(Strings([:], locale: "de").get("lunchBreak"), "Mittagspause")
        XCTAssertEqual(Strings([:], locale: "de").get("shortReportAbsence"), "Absenz")
        XCTAssertEqual(Strings(["lunchBreak": "X"], locale: "de").get("lunchBreak"), "X")
        XCTAssertEqual(Strings([:], locale: "en").fill("gradesCount", ["n": "3"]), "3 grades")
    }

    func testSoftBreaks() {
        XCTAssertEqual(Wrap.softBreaks("Herbstferien"), "Herbstferien") // 12 characters stays whole
        XCTAssertEqual(Wrap.softBreaks("Weihnachtsferien"), "Weihnachts\u{200B}ferien")
        XCTAssertEqual(Wrap.softBreaks("Projektwoche 2026"), "Projektwoche 2026")
        XCTAssertEqual(Wrap.softBreaks("Sommerferienwoche"), "Sommerferien\u{200B}woche")
        XCTAssertEqual(Wrap.softBreaks("Kurz"), "Kurz")
        XCTAssertEqual(Wrap.longestPart(Wrap.softBreaks("Weihnachtsferien")), 10)
        XCTAssertGreaterThan(Wrap.fontSize(for: "Weihnachtsferien", width: 120, min: 15, max: 26), Wrap.fontSize(for: "Weihnachtsferienzeit", width: 120, min: 15, max: 26) - 0.001)
        XCTAssertEqual(Wrap.fontSize(for: "Ferien", width: 120, min: 15, max: 26), 26)
    }

    func testSchoolYear() {
        XCTAssertEqual(SchoolYear.label(date(2026, 8, 1), calendar: cal), "2026/27")
        XCTAssertEqual(SchoolYear.label(date(2027, 7, 31), calendar: cal), "2026/27")
        XCTAssertEqual(SchoolYear.label(date(2027, 8, 1), calendar: cal), "2027/28")
        XCTAssertEqual(SchoolYear.label(date(2099, 9, 1), calendar: cal), "2099/00")
    }

    func testHolidayKnowsTheFirstSchoolDayAfterIt() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 2), end: date(2026, 11, 9))
        let a = [h, lesson("m1", "Mathe", date(2026, 11, 9, 8, 0)), lesson("m2", "Deutsch", date(2026, 11, 9, 9, 0)), lesson("d", "Spaeter", date(2026, 11, 10, 8))]
        let m = DayModel.make(snapshot: snap(a), now: date(2026, 11, 4, 10), calendar: cal)
        XCTAssertEqual(m.mode, .holiday)
        XCTAssertEqual(m.afterDay, date(2026, 11, 9))
        XCTAssertEqual(m.afterLessons.map { $0.id }, ["m1", "m2"])
    }

    func testHolidayWithoutLaterLessonsHasNoAfterDay() {
        let h = AgendaEntry(id: "h", type: .holiday, title: "Ferien", start: date(2026, 11, 2), end: date(2026, 11, 9))
        let m = DayModel.make(snapshot: snap([h]), now: date(2026, 11, 4, 10), calendar: cal)
        XCTAssertNil(m.afterDay)
        XCTAssertTrue(m.afterLessons.isEmpty)
    }

    func testSparklineRangeIsAtLeastHalfAGradeAndAtMostFive() {
        let tiny = GradesModel.normalise([4.8, 4.85])
        XCTAssertEqual(tiny[0], 0.5 - 0.025 / 0.5, accuracy: 0.0001)
        let wide = GradesModel.normalise([1, 6])
        XCTAssertEqual(wide[0], 0.0, accuracy: 0.0001)
        XCTAssertEqual(wide[1], 1.0, accuracy: 0.0001)
    }

    func testRowCountsDots() {
        let g = Grades(label: nil, average: 4.5, trend: [], subjects: [SubjectGrades(name: "A", grade: 4.5, exact: nil, dots: [GradeDot(s: 4, w: 1), GradeDot(s: 5, w: 1)])], newest: [])
        XCTAssertEqual(GradesModel(g).rows[0].count, 2)
    }
}
