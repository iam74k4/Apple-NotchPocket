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

struct DateResolverSpacingTests {
    let now: Date = {
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 16; c.hour = 11
        return Calendar(identifier: .gregorian).date(from: c)!
    }()
    let cal = Calendar(identifier: .gregorian)

    @Test func spacedJapaneseDates() {
        let r = DateResolver.resolve(in: "講演の依頼です。11 月 20 日 14 時から 1 時間", now: now, calendar: cal)
        #expect(r?.hasTime == true)
        #expect(cal.component(.day, from: r!.date) == 20 && cal.component(.hour, from: r!.date) == 14)
        let y = DateResolver.resolve(in: "納期: 2026 年 11 月 30 日", now: now, calendar: cal)
        #expect(cal.component(.month, from: y!.date) == 11 && cal.component(.day, from: y!.date) == 30)
    }

    @Test func modelDateMustBeInText() {
        let text = "11/3 羽田 08:10 → 福岡 10:05\n11/5 福岡 18:30 → 羽田 20:10"
        var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 30
        #expect(!DateResolver.isMentioned(cal.date(from: c)!, in: text, now: now, calendar: cal), "例文の 11/30 を写しただけ")
        c.day = 3
        #expect(DateResolver.isMentioned(cal.date(from: c)!, in: text, now: now, calendar: cal))
        #expect(DateResolver.mentionedDays(in: text, now: now, calendar: cal).count == 2)
    }
}

struct DateResolverEnglishTests {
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

    @Test func monthNameWithTime() {
        #expect(ymdhm(DateResolver.resolve(in: "The server maintenance is scheduled for October 20 at 10 PM.", now: now, calendar: cal)) == "2026-10-20 22:00")
        #expect(ymdhm(DateResolver.resolve(in: "Lunch on 3rd Nov, 12:30pm?", now: now, calendar: cal)) == "2026-11-03 12:30")
    }

    @Test func weekdaysAndRelative() {
        #expect(ymdhm(DateResolver.resolve(in: "Could you send me the signed contract by Friday? Thanks.", now: now, calendar: cal)) == "2026-10-23 09:00")
        #expect(ymdhm(DateResolver.resolve(in: "Let's meet next Tuesday at 3pm.", now: now, calendar: cal)) == "2026-10-20 15:00")
        #expect(ymdhm(DateResolver.resolve(in: "Can we talk tomorrow at noon?", now: now, calendar: cal)) == "2026-10-17 12:00")
        #expect(ymdhm(DateResolver.resolve(in: "Please finish it by the end of the month.", now: now, calendar: cal)) == "2026-10-31 09:00")
    }

    @Test func englishDeadlineWins() {
        let r = DateResolver.resolve(in: "We met on October 2. Please reply by October 24.", now: now, calendar: cal)
        #expect(ymdhm(r) == "2026-10-24 09:00")
    }

    @Test func wordsThatAreNotDates() {
        #expect(DateResolver.resolve(in: "May I ask a question about the monitor?", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "Thanks for the update, looks good.", now: now, calendar: cal) == nil)
    }
}


struct DateResolverReviewTests {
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

    @Test func pmBeatsBareClock() {
        #expect(ymdhm(DateResolver.resolve(in: "Meeting tomorrow at 3:30pm", now: now, calendar: cal)) == "2026-10-17 15:30")
        #expect(ymdhm(DateResolver.resolve(in: "Call tomorrow at 10:00 PM", now: now, calendar: cal)) == "2026-10-17 22:00")
        #expect(ymdhm(DateResolver.resolve(in: "明日 15:30 から", now: now, calendar: cal)) == "2026-10-17 15:30")
    }

    @Test func dateRightBeforeTime() {
        #expect(ymdhm(DateResolver.resolve(in: "10月24日15時から会議", now: now, calendar: cal)) == "2026-10-24 15:00")
        #expect(ymdhm(DateResolver.resolve(in: "11月5日10時半に伺います", now: now, calendar: cal)) == "2026-11-05 10:30")
        #expect(ymdhm(DateResolver.resolve(in: "10月24日15:00", now: now, calendar: cal)) == "2026-10-24 15:00")
        #expect(DateResolver.mentionedDays(in: "10月24日15時から会議", now: now, calendar: cal).count == 1)
    }

    @Test func fractionsAreNotDates() {
        #expect(DateResolver.resolve(in: "砂糖 1/2 カップ、塩 少々", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "大さじ 1/2 の醤油", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "Add 1/2 cup of sugar", now: now, calendar: cal) == nil)
        #expect(ymdhm(DateResolver.resolve(in: "1/2 に新年会", now: now, calendar: cal)) == "2027-01-02 09:00", "分量の言葉が無ければ日付")
    }

    @Test func unitLikeWordsStillDates() {
        #expect(DateResolver.resolve(in: "10/24 本番です", now: now, calendar: cal) != nil)
        #expect(DateResolver.resolve(in: "10/24 個人面談", now: now, calendar: cal) != nil)
        #expect(DateResolver.resolve(in: "12/1 量産開始", now: now, calendar: cal) != nil)
        #expect(DateResolver.resolve(in: "10/24 Ozawa meeting", now: now, calendar: cal) != nil)
        #expect(DateResolver.resolve(in: "1/2 本を入れる", now: now, calendar: cal) == nil, "本 のあとがひらがななら単位")
        #expect(DateResolver.resolve(in: "1/2 杯", now: now, calendar: cal) == nil)
    }

    @Test func impossibleDatesAreNotDates() {
        #expect(DateResolver.resolve(in: "2026/2/30 まで", now: now, calendar: cal) == nil)
        #expect(DateResolver.resolve(in: "2/30 に", now: now, calendar: cal) == nil)
    }
}
