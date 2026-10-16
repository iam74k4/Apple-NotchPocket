import Foundation
import Testing
@testable import TossCore

/// どんな文を投げても落ちない。ほかの文字体系の数字（アラビア・インド数字、デーヴァナーガリー数字）、絵文字、とても長い文。
struct RobustnessTests {
    static let inputs: [String] = [
        "الموعد ١٠/٢٤ الساعة ٣:٣٠",            // アラビア・インド数字
        "बैठक १०/२४ को ३ बजे",                  // デーヴァナーガリー数字
        "会議 ①/② 10月２４日 １５時",            // 丸数字と全角
        "合計 ١٬٢٠٠ 円",                         // アラビアの桁区切り
        "🗓️ 10/24 🕒 3:30pm 💰 Total $12.25",
        "99/99 99:99 合計 9999999999999999999999 円 999999 時間 99999 分",
        String(repeating: "来週の火曜 10/24 合計 1,000 円 ", count: 400),
        "", " ", "/", "時", "円", "Total", "１/２",
    ]

    @Test func otherDigitsAreRead() {
        #expect(TextNormalizer.ascii("١٠/٢٤ ٣:٣٠") == "10/24 3:30")
        #expect(TextNormalizer.ascii("१२३") == "123")
        #expect(TextNormalizer.ascii("１０月２４日") == "10月24日")
        #expect(TextNormalizer.ascii("見積 合計") == "見積 合計", "数字が無ければそのまま")
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 16
        let cal = Calendar(identifier: .gregorian)
        let r = DateResolver.resolve(in: "الموعد ١٠/٢٤", now: cal.date(from: c)!, calendar: cal)
        #expect(r.map { cal.component(.day, from: $0.date) } == 24)
    }

    @Test func resolversNeverCrash() {
        for text in Self.inputs {
            _ = DateResolver.resolve(in: text)
            _ = DateResolver.mentionedDays(in: text)
            _ = AmountResolver.resolve(in: text)
            _ = DurationResolver.minutes(in: text)
            _ = AskContext.legs(in: text)
            _ = AskContext.keyBigrams(text)
        }
    }
}
