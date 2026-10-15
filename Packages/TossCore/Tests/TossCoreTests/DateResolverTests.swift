import Foundation
import Testing
@testable import TossCore

struct DateResolverTests {
    // 2026-10-16 は金曜
    let now: Date = {
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 16; c.hour = 11
        return Calendar(identifier: .gregorian).date(from: c)!
    }()
    let cal = Calendar(identifier: .gregorian)

    func ymdhm(_ r: DateResolver.Resolved?) -> String? {
        guard let d = r?.date else { return nil }
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        return String(format: "%04d-%02d-%02d %02d:%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!)
    }

    @Test func nextWeekTuesday() {
        let r = DateResolver.resolve(in: "佐藤です。来週の火曜に打ち合わせをお願いできますか？", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-20 09:00")
        #expect(r?.phrase == "来週の火曜")
        #expect(r?.hasTime == false)
    }

    @Test func nextWeekFridayWithTime() {
        let r = DateResolver.resolve(in: "鈴木です。来週の金曜 15 時に打ち合わせできますか？", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-23 15:00")
        #expect(r?.hasTime == true)
    }

    @Test func tomorrowWithTime() {
        let r = DateResolver.resolve(in: "高橋です。明日の 10 時の面談、13 時に変更できますか？", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-17 10:00")
    }

    @Test func explicitSlashDate() {
        let r = DateResolver.resolve(in: "田中です。見積の期限、10/24（金）まで延ばせますか？", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-24 09:00")
    }

    @Test func explicitKanjiDateAndAfternoon() {
        let r = DateResolver.resolve(in: "11月30日 午後3時半に納品します。", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-11-30 15:30")
    }

    @Test func pastMonthDayRollsToNextYear() {
        let r = DateResolver.resolve(in: "1/15 までにお願いします。", now: now, calendar: cal)
        #expect(ymdhm(r) == "2027-01-15 09:00")
    }

    @Test func bareWeekdayIsNextOccurrence() {
        // 今日は金曜。「金曜まで」は来週の金曜
        let r = DateResolver.resolve(in: "金曜までに更新版をもらえると助かります。", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-23 09:00")
        let m = DateResolver.resolve(in: "月曜に送ります。", now: now, calendar: cal)
        #expect(ymdhm(m) == "2026-10-19 09:00")
    }

    @Test func thisWeekSundayAndEndOfMonth() {
        #expect(ymdhm(DateResolver.resolve(in: "今週の日曜", now: now, calendar: cal)) == "2026-10-18 09:00")
        #expect(ymdhm(DateResolver.resolve(in: "月末締めです", now: now, calendar: cal)) == "2026-10-31 09:00")
        #expect(ymdhm(DateResolver.resolve(in: "来月末まで", now: now, calendar: cal)) == "2026-11-30 09:00")
        #expect(ymdhm(DateResolver.resolve(in: "来月5日に", now: now, calendar: cal)) == "2026-11-05 09:00")
    }

    @Test func daysAndWeeksAhead() {
        #expect(ymdhm(DateResolver.resolve(in: "3日後に返事します", now: now, calendar: cal)) == "2026-10-19 09:00")
        #expect(ymdhm(DateResolver.resolve(in: "2週間後の納品", now: now, calendar: cal)) == "2026-10-30 09:00")
    }

    @Test func fullWidthDigits() {
        let r = DateResolver.resolve(in: "１０／２４　１５時まで", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-24 15:00")
    }

    @Test func noDateInDurationsOrMemos() {
        #expect(DateResolver.resolve(in: "3日間の出張でした。10日分の経費を精算します。", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "Apple の Foundation Models のドキュメント", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "合計 1,284,000 円です。", now: now, calendar: cal) == nil)
    }

    @Test func deadlineMarkerWins() {
        let r = DateResolver.resolve(in: "10/20 に送った見積、10/24 までに返事をください。", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-24 09:00")
        #expect(r?.phrase == "10/24")
    }

    @Test func firstMentionWins() {
        let r = DateResolver.resolve(in: "明日までに送ります。来週の金曜は休みです。", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-17 09:00")
    }
}
