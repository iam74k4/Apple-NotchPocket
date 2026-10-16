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

    @Test func primaryButton() {
        // 依頼で下書きがあれば、期限があっても返事をコピー（リマインダーにしない）
        var reply = item("伊藤さんから", kind: "依頼 · 返事が要る", draft: "はい、伺います。", due: at(18, 14), timed: true)
        reply.understanding?.suggestedDestination = "reminder"
        #expect(NextActions.primary(for: reply, now: now) == Destinations.copyReply)
        // 訳があれば訳をコピー
        var memo = item("メモ", kind: "メモ")
        memo.translated = "A memo"
        #expect(NextActions.primary(for: memo, now: now) == Destinations.translate)
        // 行動の無い画像は固定の順の先頭
        var image = Item.file(path: "/tmp/a.png")
        image.understanding = Understanding(kind: "画像", title: "スクリーンショット")
        #expect(NextActions.primary(for: image, now: now) == Destinations.imageToJPEG)
        // 片付けた物にはリマインダーを勧めない
        var done = item("済んだ期限", kind: "情報", due: at(20), timed: false)
        done.doneAt = now
        #expect(NextActions.primary(for: done, now: now) == Destinations.copy)
        // モデルが消すを勧めても主ボタンにしない
        var odd = item("変な提案", kind: "メモ")
        odd.understanding?.suggestedDestination = "remove"
        #expect(NextActions.primary(for: odd, now: now) == Destinations.copy)
    }

    @Test func overdue() {
        let dated = NextActions.action(for: item("昨日まで", kind: "情報", due: at(16), timed: false), now: now)
        #expect(dated?.isOverdue(now: now, calendar: cal) == true)
        let today = NextActions.action(for: item("今日まで", kind: "情報", due: at(17, 0), timed: false), now: now)
        #expect(today?.isOverdue(now: now, calendar: cal) == false, "日付だけの今日はまだ期限切れでない")
        let earlier = NextActions.action(for: item("今朝 9 時", kind: "情報", due: at(17, 9), timed: true), now: now)
        #expect(earlier?.isOverdue(now: now, calendar: cal) == true, "時刻があれば今と比べる")
        let later = NextActions.action(for: item("今日 17 時", kind: "情報", due: at(17, 17), timed: true), now: now)
        #expect(later?.isOverdue(now: now, calendar: cal) == false)
        let reply = NextActions.action(for: item("返事", kind: "依頼", draft: "はい"), now: now)
        #expect(reply?.isOverdue(now: now, calendar: cal) == false, "期限の無い返事は期限切れにならない")
    }

    @Test func glanceLine() {
        let reply = item("返事", kind: "依頼 · 返事が要る", draft: "はい、伺います。", due: at(18), timed: false)
        #expect(Glance.line(for: reply, now: now) == .draft("はい、伺います。"))
        let pay = item("請求書", kind: "書類", due: at(24), timed: false, facts: [Fact(label: "合計", value: "¥12,000")])
        #expect(Glance.line(for: pay, now: now) == .pay(amount: "¥12,000", due: at(24), timed: false))
        let event = item("打ち合わせ", kind: "書類", due: at(21, 14), timed: true, facts: [Fact(label: "日時", value: "10/21 14 時"), Fact(label: "場所", value: "御社")])
        #expect(Glance.line(for: event, now: now) == .event(due: at(21, 14), timed: true, place: "御社"))
        let noPlace = item("勉強会", kind: "情報", due: at(22, 10), timed: true)
        #expect(Glance.line(for: noPlace, now: now) == .event(due: at(22, 10), timed: true, place: nil))
        let due = item("資料", kind: "情報", due: at(18), timed: false)
        #expect(Glance.line(for: due, now: now) == .due(at(18), timed: false))
        var translated = item("英語のメモ", kind: "メモ")
        translated.translated = "訳した文"
        #expect(Glance.line(for: translated, now: now) == .translation("訳した文"))
        var summarized = Item.file(path: "/tmp/見積.pdf")
        summarized.understanding = Understanding(kind: "書類", title: "見積", summary: "改修の見積。")
        #expect(Glance.line(for: summarized, now: now) == .summary("改修の見積。"))
        var receipt = Item.file(path: "/tmp/IMG_1.HEIC")
        receipt.understanding = Understanding(kind: "画像", title: "レシート", facts: [Fact(label: "合計", value: "1,300"), Fact(label: "日付", value: "10/16"), Fact(label: "店", value: "COFFEE")])
        #expect(Glance.line(for: receipt, now: now) == .facts([Fact(label: "合計", value: "1,300"), Fact(label: "日付", value: "10/16")]), "要約が無ければ事実を 2 つまで")
        var blank = item("空の要約", kind: "メモ")
        blank.understanding?.summary = "  "
        #expect(Glance.line(for: blank, now: now) == .source)
        #expect(Glance.line(for: Item.text("読む前")!, now: now) == .source)
        // 片付けた返事は下書きを出さない
        var done = reply
        done.doneAt = now
        #expect(Glance.line(for: done, now: now) == .source)
    }

    @Test func mailRequestsReplyInMail() {
        var mail = item("見積の件", kind: "依頼 · 返事が要る", draft: "山田さん、承知しました。")
        mail.mail = Item.MailInfo(name: "山田 太郎", address: "taro@example.jp", subject: "見積の件")
        #expect(NextActions.action(for: mail, now: now)?.primary == Destinations.replyMail)
        #expect(NextActions.primary(for: mail, now: now) == Destinations.replyMail)
        let groups = Destinations.menu(for: mail, primary: Destinations.replyMail, isAction: true)
        #expect(groups.first?.first == Destinations.copyReply, "返事をコピーはメニューの先頭に残る")
        #expect(!groups.flatMap { $0 }.contains(Destinations.replyMail))
        let plain = item("依頼", kind: "依頼", draft: "はい")
        #expect(NextActions.action(for: plain, now: now)?.primary == Destinations.copyReply, "メールでなければ今まで通り")
    }
}
