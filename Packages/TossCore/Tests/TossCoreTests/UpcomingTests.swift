import Foundation
import Testing
@testable import TossCore

struct UpcomingTests {
    let cal = Calendar(identifier: .gregorian)
    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date {
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = d; c.hour = h; c.minute = m
        return cal.date(from: c)!
    }
    func item(_ title: String, due: Date?) -> Item {
        var i = Item.text(title)!
        i.understanding = Understanding(kind: "依頼", title: title, dueDate: due)
        return i
    }

    @Test func labels() {
        let now = at(16, 11)
        #expect(Upcoming.label(for: at(16, 15), now: now, calendar: cal) == "今日 15:00")
        #expect(Upcoming.label(for: at(16, 9), now: now, calendar: cal) == "今日", "時刻のない期限は日だけ")
        #expect(Upcoming.label(for: at(17, 10, 30), now: now, calendar: cal) == "明日 10:30")
        #expect(Upcoming.label(for: at(18, 0), now: now, calendar: cal) == "明後日")
        #expect(Upcoming.label(for: at(16, 10), now: now, calendar: cal) == "期限切れ")
        #expect(Upcoming.label(for: at(15, 9), now: now, calendar: cal) == "期限切れ")
    }

    @Test func nineOClockMeetingKeepsItsTime() {
        let now = at(16, 8)
        var meeting = item("定例", due: at(17, 9))
        meeting.understanding?.dueHasTime = true
        let list = Upcoming.list([meeting], now: now, calendar: cal)
        #expect(list.first?.label == "明日 9:00")
        #expect(list.first?.time == "9:00")
        #expect(meeting.understanding?.dueIsTimed == true)
        var dayOnly = item("締切", due: at(17, 9))
        dayOnly.understanding?.dueHasTime = false
        #expect(Upcoming.list([dayOnly], now: now, calendar: cal).first?.label == "明日")
    }

    @Test func listsSoonestFirstAndSkipsFarOrOld() {
        let now = at(16, 11)
        let items = [item("来週", due: at(23, 9)), item("明日", due: at(17, 10)), item("なし", due: nil),
                     item("先週", due: at(9, 9)), item("昨日", due: at(15, 9)), item("今日", due: at(16, 15))]
        let list = Upcoming.list(items, now: now, calendar: cal)
        #expect(list.map(\.item.title) == ["昨日", "今日", "明日"])
        #expect(list.first?.overdue == true)
    }
}
