import Foundation
import Testing
@testable import TossCore

struct AskContextTests {
    let items: [Item] = {
        var receipt = Item(kind: .image, title: "IMG_0412.HEIC", path: "/tmp/IMG_0412.HEIC")
        receipt.extractedText = "COFFEE & CO\nカフェラテ 580\n合計 1,300\nお預かり 2,000 お釣り 700"
        var quote = Item(kind: .file, title: "見積書.pdf", path: "/tmp/見積書.pdf")
        quote.extractedText = "見積書\n合計金額: 1,284,000 円（税込）\n納期: 2026 年 11 月 30 日"
        var trip = Item(kind: .file, title: "旅程.txt", path: "/tmp/旅程.txt")
        trip.extractedText = "11/3 羽田 08:10 → 福岡 10:05 ANA245\n11/3 ホテル: 博多グリーンホテル"
        var contract = Item(kind: .file, title: "業務委託契約書_案.pdf", path: "/tmp/c.pdf")
        contract.extractedText = "業務委託契約書（案）\n報酬: 月額 500,000 円（税別）"
        return [Item.text("買い物: 牛乳、卵")!, receipt, Item.text("TODO\n- 請求書を送る")!, trip, quote, contract]
    }()

    @Test func picksTheItemTheQuestionIsAbout() {
        #expect(AskContext.rank(question: "見積の合計はいくら？", items: items).first?.title == "見積書.pdf")
        #expect(AskContext.rank(question: "コーヒーのレシートの合計は？", items: items).first?.title == "IMG_0412.HEIC")
        #expect(AskContext.rank(question: "福岡行きの飛行機は何時に出る？", items: items).first?.title == "旅程.txt")
        #expect(AskContext.rank(question: "業務委託の報酬は月いくら？", items: items).first?.title == "業務委託契約書_案.pdf")
    }

    @Test func arrowsBecomeDepartureAndArrival() {
        #expect(AskContext.legs(in: "11/3 羽田 08:10 → 福岡 10:05 ANA245\n11/5 福岡 18:30 → 羽田 20:10") ==
                ["福岡行き: 羽田を 08:10 に出発、福岡に 10:05 に到着", "羽田行き: 福岡を 18:30 に出発、羽田に 20:10 に到着"])
        #expect(AskContext.legs(in: "会議 10:00 から") == [])
    }

    @Test func noMatchKeepsNewestFirst() {
        #expect(AskContext.rank(question: "こんにちは", items: items).first?.title == items.first?.title)
    }

    @Test func contextCarriesRuleReadAmountAndStaysInBudget() {
        let text = AskContext.build(question: "コーヒーのレシートの合計は？", items: items, budget: 600)
        #expect(text.hasPrefix("■ [画像] IMG_0412.HEIC"))
        #expect(text.contains("金額（合計）: 1,300"))
        #expect(text.count <= 600 + 900)
    }

    @Test func englishQuestionsGetEnglishLabels() {
        #expect(AskContext.isEnglish("What is the invoice total?"))
        #expect(!AskContext.isEnglish("請求書の合計は？"))
        #expect(!AskContext.isEnglish("Invoice の合計は？"), "かなや漢字が混ざれば日本語")
        #expect(!AskContext.isEnglish("123?"), "文字が無ければ日本語のまま")
        var invoice = Item.text("Invoice 1042. Total $1,296.00. Due Oct 23.")!
        invoice.understanding = Understanding(kind: "書類", title: "Invoice 1042 from Acme", facts: [Fact(label: "Total", value: "$1,296.00")],
                                              dueDate: Date(timeIntervalSince1970: 1_792_000_000))
        let en = AskContext.build(question: "What is the invoice total?", items: [invoice])
        #expect(en.contains("Gist: Invoice 1042 from Acme") && en.contains("Facts: Total $1,296.00") && en.contains("Due: ") && en.contains("Text: "))
        #expect(!en.contains("要点") && !en.contains("期限・日時") && !en.contains("本文"))
        let ja = AskContext.build(question: "請求書の合計は？", items: [invoice])
        #expect(ja.contains("要点: ") && ja.contains("期限・日時: "))
        #expect(AskContext.legs(in: "11/3 羽田 08:10 → 福岡 10:05", english: true) == ["to 福岡: departs 羽田 at 08:10, arrives 福岡 at 10:05"])
    }
}
