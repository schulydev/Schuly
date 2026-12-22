import Foundation
@testable import SchulyCore

func calendar(_ tz: String = "Europe/Zurich") -> Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: tz)!
    c.firstWeekday = 2
    return c
}

func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, tz: String = "Europe/Zurich") -> Date {
    var comps = DateComponents()
    comps.year = y; comps.month = mo; comps.day = d; comps.hour = h; comps.minute = mi
    return calendar(tz).date(from: comps)!
}

func lesson(_ id: String, _ title: String, _ start: Date, minutes: Int? = 45) -> AgendaEntry {
    AgendaEntry(id: id, type: .lesson, title: title, place: "B204", start: start, end: minutes.map { start.addingTimeInterval(Double($0) * 60) })
}

func snap(_ agenda: [AgendaEntry]) -> Snapshot {
    var s = Snapshot.signedOut
    s.state = .ready
    s.agenda = agenda
    return s
}

func fixtureURL() -> URL {
    URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/snapshot.json")
}
