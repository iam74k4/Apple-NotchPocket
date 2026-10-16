import Foundation
import Testing
@testable import TossCore

struct NextActionsTests {
    let cal = Calendar(identifier: .gregorian)
    var now: Date { var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 17; c.hour = 11; return cal.date(from: c)! }
    func at(_ day: Int, _ hour: Int = 9) -> Date { var c = DateComponents(); c.year = 2026; c.month = 10; c.day = day; c.hour = hour; return cal.date(from: c)! }

    func item(_ title: String, kind: String, draft: String? = nil, due: Date? = nil, timed: Bool? = nil, facts: [Fact] = [], created: Int = 0) -> Item {
        var i = Item.text(title, now: Date(timeIntervalSince1970: TimeInterval(1_000_000 + created)))!
        var u = Understanding(kind: kind, title: title, draft: draft, facts: facts, dueDate: due)
        u.dueHasTime = timed
        i.understanding = u
        return i
    }

    @Test func kindsAndPrimaryButtons() {
        let reply = NextActions.action(for: item("田中さんから", kind: "依頼 · 返事が要る", draft: "田中さん、大丈夫です。"), now: now)
        #expect(reply?.kind == .reply && reply?.primary == Destinations.copyReply)
        let pay = NextActions.action(for: item("請求書", kind: "書類", due: at(30), timed: false, facts: [Fact(label: "合計", value: "¥88,000")]), now: now)
        #expect(pay?.kind == .pay && pay?.amount == "¥88,000" && pay?.primary == Destinations.reminder)
        let event = NextActions.action(for: item("社内イベント", kind: "書類", due: at(28, 13), timed: true), now: now)
        #expect(event?.kind == .event && event?.primary == Destinations.calendar)
        let due = NextActions.action(for: item("資料を出す", kind: "情報", due: at(20), timed: false), now: now)
        #expect(due?.kind == .due)
    }

    @Test func notActions() {
        #expect(NextActions.action(for: item("メモ", kind: "メモ"), now: now) == nil, "日付も依頼も無い")
        #expect(NextActions.action(for: item("レシート", kind: "画像", due: at(15), timed: false, facts: [Fact(label: "合計", value: "1,300")]), now: now) == nil, "過ぎた日の金額は払い済み")
        #expect(NextActions.action(for: item("古い", kind: "情報", due: at(1), timed: false), now: now) == nil, "14 日より前の期限切れは出さない")
        var done = item("済んだ返事", kind: "依頼 · 返事が要る", draft: "はい")
        done.doneAt = now
        #expect(NextActions.action(for: done, now: now) == nil)
        var unread = Item.text("まだ読んでいない")!
        unread.understanding = nil
        #expect(NextActions.action(for: unread, now: now) == nil)
    }

    @Test func urgentFirst() {
        let items = [
            item("来週の期限", kind: "情報", due: at(24), timed: false, created: 1),
            item("返事 古い", kind: "依頼 · 返事が要る", draft: "はい", created: 2),
            item("期限切れ", kind: "情報", due: at(16), timed: false, created: 3),
            item("今日 17 時", kind: "情報", due: at(17, 17), timed: true, created: 4),
            item("返事 新しい", kind: "依頼 · 返事が要る", draft: "はい", created: 5),
            item("明日", kind: "情報", due: at(18), timed: false, created: 6),
        ]
        #expect(NextActions.list(items, now: now, calendar: cal).map(\.item.title) == ["期限切れ", "今日 17 時", "返事 新しい", "返事 古い", "明日", "来週の期限"])
    }
}
