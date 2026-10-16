import Testing
@testable import TossCore

struct DurationResolverTests {
    @Test func ranges() {
        #expect(DurationResolver.minutes(in: "日時: 11 月 28 日（土）13:00〜17:00") == 240)
        #expect(DurationResolver.minutes(in: "15 時から 16 時半まで") == 90)
        #expect(DurationResolver.minutes(in: "１０：００－１１：３０") == 90)
    }

    @Test func lengths() {
        #expect(DurationResolver.minutes(in: "明後日の 15 時から 30 分ほど、お時間いただけますか") == 30)
        #expect(DurationResolver.minutes(in: "11 月 20 日 14 時から 1 時間、テーマは") == 60)
        #expect(DurationResolver.minutes(in: "1 時間半の打ち合わせ") == 90)
        #expect(DurationResolver.minutes(in: "Can we talk for 45 minutes tomorrow?") == 45)
        #expect(DurationResolver.minutes(in: "Let's meet for an hour.") == 60)
    }

    @Test func reviewCases() {
        #expect(DurationResolver.minutes(in: "明日 10時15分から打ち合わせ") == nil, "時刻の分は長さではない")
        #expect(DurationResolver.minutes(in: "2時間前に集合") == nil)
        #expect(DurationResolver.minutes(in: "Can we talk for half an hour?") == 30)
        #expect(DurationResolver.minutes(in: "明日 10時15分から 45 分ほど") == 45)
    }

    @Test func notDurations() {
        #expect(DurationResolver.minutes(in: "10 分前に集合してください") == nil)
        #expect(DurationResolver.minutes(in: "見積の期限、10/24 まで延ばせますか") == nil)
        #expect(DurationResolver.minutes(in: "Wi-Fi が切れます") == nil)
    }
}
