package com.schuly.app.widgets

import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LogicTest {
    private val zone = ZoneId.of("Europe/Zurich")
    private fun ms(y: Int, m: Int, d: Int, h: Int = 0, min: Int = 0) = LocalDateTime.of(y, m, d, h, min).atZone(zone).toInstant().toEpochMilli()
    private fun lesson(title: String, d: Int, from: Int, fromMin: Int, to: Int, toMin: Int, type: String = "lesson") = Entry(title + d + from, type, title, null, null, ms(2026, 11, d, from, fromMin), ms(2026, 11, d, to, toMin))

    private val friday = listOf(lesson("Maths", 6, 8, 15, 9, 0), lesson("English", 6, 10, 10, 11, 45), lesson("Maths", 10, 8, 15, 9, 0))

    @Test fun runningLessonLeadsTheDay() {
        val v = resolveToday(friday, ms(2026, 11, 6, 8, 30), zone)
        assertEquals(Kind.RUNNING, v.kind)
        assertEquals("Maths", v.current?.title)
        assertEquals(listOf("English"), v.following.map { it.title })
        assertEquals(0.33f, v.progress(ms(2026, 11, 6, 8, 30)), 0.01f)
    }

    @Test fun betweenLessonsTheNextOneIsShown() {
        val v = resolveToday(friday, ms(2026, 11, 6, 9, 30), zone)
        assertEquals(Kind.NEXT, v.kind)
        assertEquals("English", v.next?.title)
        assertEquals(true, v.isToday)
        // lesson, a 70 minute break, lesson
        assertEquals(listOf(false, true, false), v.rows.map { it.isBreak })
    }

    @Test fun afterTheLastLessonTheNextSchoolDayComes() {
        val v = resolveToday(friday, ms(2026, 11, 6, 12, 0), zone)
        assertEquals(Kind.NEXT, v.kind)
        assertEquals(LocalDate.of(2026, 11, 10), v.day)
        assertEquals(false, v.isToday)
    }

    @Test fun aHolidayCoveringTodaySaysSo() {
        val holiday = Entry("h", "holiday", "Herbstferien", null, null, ms(2026, 11, 2), ms(2026, 11, 6, 23, 59))
        val v = resolveToday(friday.drop(2) + holiday, ms(2026, 11, 6, 10, 0), zone)
        assertEquals(Kind.HOLIDAY, v.kind)
        assertEquals("Herbstferien", v.holidayTitle)
        assertEquals(LocalDate.of(2026, 11, 6), v.holidayUntil)
    }

    @Test fun aHolidayKnowsTheFirstSchoolDayAfterIt() {
        val holiday = Entry("h", "holiday", "Herbstferien", null, null, ms(2026, 11, 2), ms(2026, 11, 6, 23, 59))
        val v = resolveToday(friday.drop(2) + holiday, ms(2026, 11, 6, 10, 0), zone)
        assertEquals(LocalDate.of(2026, 11, 10), v.afterDay)
        assertEquals(1, v.afterRows.size)
    }

    @Test fun aLongBreakAroundNoonIsLunch() {
        val rows = dayRows(listOf(lesson("Maths", 6, 10, 10, 11, 45), lesson("Sport", 6, 12, 45, 14, 20), lesson("Last", 6, 14, 30, 15, 15)), LocalDate.of(2026, 11, 6), zone)
        assertEquals(listOf(false, true, false, true, false), rows.map { it.isBreak })
        assertEquals(true, rows[1].isLunch(zone))
        assertEquals(false, rows[3].isLunch(zone))
    }

    @Test fun nothingAtAllIsEmpty() {
        assertEquals(Kind.EMPTY, resolveToday(emptyList(), ms(2026, 11, 6, 10, 0), zone).kind)
    }

    @Test fun aTestFillsItsSlot() {
        val v = resolveToday(listOf(lesson("Maths", 6, 8, 15, 9, 0, "test")), ms(2026, 11, 6, 8, 30), zone)
        assertEquals(Kind.RUNNING, v.kind)
        assertEquals(true, v.current?.isTest)
    }

    @Test fun anEventIsNoSlotAndMakesNoBreak() {
        val rows = dayRows(listOf(lesson("Maths", 6, 8, 15, 9, 0), lesson("Trip", 6, 9, 20, 9, 50, "event"), lesson("English", 6, 10, 10, 11, 0)), LocalDate.of(2026, 11, 6), zone)
        assertEquals(listOf(false, false, true, false), rows.map { it.isBreak })
    }

    @Test fun theNextBoundaryIsTheNextStartOrEnd() {
        assertEquals(ms(2026, 11, 6, 9, 0), nextBoundary(friday, ms(2026, 11, 6, 8, 50), zone))
        // a running lesson is redrawn every ten minutes
        assertEquals(ms(2026, 11, 6, 8, 25), nextBoundary(friday, ms(2026, 11, 6, 8, 15), zone))
        // with nothing near, the day ends at midnight
        assertEquals(ms(2026, 11, 7), nextBoundary(listOf(), ms(2026, 11, 6, 15, 0), zone))
    }

    @Test fun gradeToneScaleAndDots() {
        assertEquals(Tone.BAD, tone(3.75))
        assertEquals(Tone.WARN, tone(4.25))
        assertEquals(Tone.OK, tone(4.5))
        assertEquals(Tone.GOOD, tone(5.0))
        assertEquals(3, scaleStart(listOf(4.0, 5.5)))
        assertEquals(2, scaleStart(listOf(2.5, 5.5)))
        assertEquals("5.3", oneDecimal(5.25))
        assertEquals("3.75", gradeLabel(3.75))
        assertEquals("4.5", gradeLabel(4.5))
    }

    @Test fun anUnknownSnapshotVersionReadsAsNothing() {
        assertNull(Snapshot.parse("""{"v":2,"state":"ready"}"""))
        assertNull(Snapshot.parse(null))
    }

    @Test fun compoundsBreakBeforeAKnownTailWithAHyphen() {
        assertEquals(listOf("Weihnachts-", "ferien"), splitCompound("Weihnachtsferien"))
        assertEquals(listOf("Multi-", "Test"), splitCompound("Multi-Test"))
        assertEquals(listOf("Mathematik"), splitCompound("Mathematik"))
        assertEquals(listOf("Prüfung"), splitCompound("Prüfung"))
    }

    @Test fun aSnapshotRunsOutAfterItsLastDay() {
        val s = Snapshot.SIGNED_OUT.copy(generated = ms(2026, 11, 6))
        assertEquals(false, s.ranOut(ms(2026, 12, 17)))
        assertEquals(true, s.ranOut(ms(2026, 12, 19)))
        assertEquals(false, Snapshot.SIGNED_OUT.ranOut(ms(2026, 12, 19)))
    }

    @Test fun theWeekStaysUntilItsLastLessonIsOver() {
        val running = resolveWeek(friday, ms(2026, 11, 6, 11, 0), zone)
        assertEquals(LocalDate.of(2026, 11, 2), running.days.first())
        assertEquals(5, running.days.size)
        assertEquals(2, running.blocks[4].size)
        assertEquals(8 to 12, running.from to running.to)
        assertEquals(LocalDate.of(2026, 11, 9), resolveWeek(friday, ms(2026, 11, 6, 12, 0), zone).days.first())
    }

    @Test fun aLessonOnSaturdayAddsItsDay() {
        val v = resolveWeek(friday + lesson("Lab", 7, 9, 0, 10, 0), ms(2026, 11, 6, 9, 0), zone)
        assertEquals(6, v.days.size)
    }

    @Test fun overlappingLessonsShareTheirColumn() {
        val b = lanes(listOf(lesson("A", 6, 8, 0, 10, 0), lesson("B", 6, 9, 0, 11, 0), lesson("C", 6, 11, 0, 12, 0)))
        assertEquals(listOf(0 to 2, 1 to 2, 0 to 1), b.map { it.lane to it.lanes })
    }

    @Test fun comingUpKeepsToTheKindsAskedFor() {
        val now = ms(2026, 11, 6, 9, 30)
        val s = Snapshot.SIGNED_OUT.copy(
            agenda = listOf(lesson("Today's test", 6, 10, 0, 11, 0, "test"), lesson("Over", 6, 8, 0, 9, 0, "test")),
            upcoming = listOf(Coming("event", "Evening", null, ms(2026, 11, 9, 19), null), Coming("holiday", "Autumn", null, ms(2026, 11, 1), ms(2026, 11, 6))),
        )
        assertEquals(listOf("Today's test", "Evening"), comingUp(s, now, zone, tests = true, events = true, holidays = true).map { it.title })
        assertEquals(listOf("Evening"), comingUp(s, now, zone, tests = false, events = true, holidays = true).map { it.title })
    }

    @Test fun theGridGivesEveryActionTheMostRoom() {
        assertEquals(listOf(4), gridOf(4, 360f, 100f))
        assertEquals(listOf(2, 2), gridOf(4, 176f, 208f))
        assertEquals(listOf(1, 1, 1), gridOf(3, 65f, 274f))
        for (n in 1..8) for ((w, h) in listOf(65f to 130f, 143f to 130f, 299f to 274f)) assertEquals(n, gridOf(n, w, h).sum())
    }

    @Test fun longNamesBreakBeforeAKnownPart() {
        assertEquals(listOf("Weihnachts-", "ferien"), splitCompound("Weihnachtsferien"))
        assertEquals(listOf("Sport"), splitCompound("Sport"))
    }
}
