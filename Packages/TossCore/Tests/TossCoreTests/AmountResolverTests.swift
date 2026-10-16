import Testing
@testable import TossCore

struct AmountResolverTests {
    @Test func receiptTotalNotChange() {
        let r = AmountResolver.resolve(in: "COFFEE & CO\n2026/10/16 12:21\nカフェラテ 580\nサンドイッチ 720\n合計 1,300\nお預かり 2,000 お釣り 700")
        #expect(r == .init(label: "合計", value: "1,300"))
    }

    @Test func quoteTotalWithYen() {
        let r = AmountResolver.resolve(in: "見積書\n件名: Web サイト改修\n合計金額: 1,284,000 円（税込）\n納期: 2026 年 11 月 30 日")
        #expect(r == .init(label: "合計", value: "1,284,000 円"))
    }

    @Test func contractMonthlyFee() {
        let r = AmountResolver.resolve(in: "業務委託契約書（案）\n契約期間: 2026 年 11 月 1 日から\n報酬: 月額 500,000 円（税別）\n支払: 翌月末")
        #expect(r == .init(label: "報酬", value: "500,000 円"))
    }

    @Test func honorariumInManYen() {
        let r = AmountResolver.resolve(in: "伊藤です。講演の依頼です。11 月 20 日 14 時から 1 時間。謝礼は 3 万円です。")
        #expect(r == .init(label: "謝礼", value: "3 万円"))
    }

    @Test func fullWidthAndYenMark() {
        #expect(AmountResolver.resolve(in: "ご請求金額　￥１２，８００")?.value == "¥12,800")
        #expect(AmountResolver.resolve(in: "Total ¥4,500")?.value == "¥4,500")
    }

    @Test func englishReceiptAndInvoice() {
        let receipt = "BLUE BOTTLE COFFEE\nLatte 6.50\nCroissant 4.75\nSubtotal 11.25\nTax 1.00\nTotal 12.25\nCash 20.00\nChange 7.75"
        #expect(AmountResolver.resolve(in: receipt) == .init(label: "合計", value: "12.25"))
        let invoice = "INVOICE #1042\nSubtotal $1,200.00\nTax $96.00\nTotal $1,296.00\nDue date: November 11, 2026"
        #expect(AmountResolver.resolve(in: invoice)?.value == "$1,296.00")
        #expect(AmountResolver.resolve(in: "Amount due: €450")?.value == "€450")
    }

    @Test func strongestWordWinsOverEarlierLine() {
        #expect(AmountResolver.resolve(in: "コーヒー 税込 480円\nケーキ 520円\n合計 1,000円")?.value == "1,000円")
    }

    @Test func noKeywordNoAmount() {
        #expect(AmountResolver.resolve(in: "数量は 50 台、納品は 12 月上旬を希望します。") == nil)
        #expect(AmountResolver.resolve(in: "第 3 四半期の売上は前年比 12% 増でした。") == nil)
        #expect(AmountResolver.resolve(in: "料金について相談させてください。") == nil)
        #expect(AmountResolver.resolve(in: "費用は 2 名分です") == nil)
    }
}
