import XCTest
import TossCore
@testable import Toss

/// 「ポケットに聞く」の正答率。固定のポケット（8 件）に固定の質問をして、答えに正しい値が入っているかを数える。
/// Apple Intelligence が使える Mac でだけ動く。`make eval` で読みの計測と一緒に回る。
final class AskEvalTests: XCTestCase {
    static func pocket() -> [Item] {
        func file(_ title: String, _ text: String, kind: ItemKind = .file, u: Understanding? = nil) -> Item {
            var i = Item(kind: kind, title: title, path: "/tmp/" + title)
            i.extractedText = text
            i.understanding = u
            return i
        }
        var c = DateComponents(); c.year = 2026; c.month = 11; c.day = 30
        let nov30 = Calendar.current.date(from: c)
        // 新しい順。聞かれる物の多くは 7 件目以降にある（直近 6 件だけを見ると答えられない）
        return [
            Item.url(URL(string: "https://developer.apple.com/documentation/foundationmodels")!),
            Item.text("TODO\n- 請求書を送る\n- 経費を精算\n- 鍵を更新")!,
            Item.text("田中です。見積の期限、10/24（金）まで延ばせますか？木曜に更新版をもらえると助かります。")!,
            Item.text("社内勉強会のお知らせ。11/14（金）17 時から、テーマは Swift の並行性です。参加は任意です。")!,
            file("IMG_0412.HEIC", "COFFEE & CO\n2026/10/16 12:21\nカフェラテ 580\nサンドイッチ 720\n合計 1,300\nお預かり 2,000 お釣り 700", kind: .image),
            Item.text("買い物: 牛乳、卵、食パン、コーヒー豆")!,
            file("旅程.txt", "11/3 羽田 08:10 → 福岡 10:05 ANA245\n11/3 ホテル: 博多グリーンホテル\n11/5 福岡 18:30 → 羽田 20:10"),
            file("見積書.pdf", "見積書\n株式会社サンプル 御中\n件名: Web サイト改修\n合計金額: 1,284,000 円（税込）\n納期: 2026 年 11 月 30 日",
                 u: Understanding(kind: "書類", title: "見積書 · 合計 1,284,000 円、納期 11/30", facts: [Fact(label: "金額", value: "1,284,000 円")], dueDate: nov30)),
            file("業務委託契約書_案.pdf", "業務委託契約書（案）\n甲: 株式会社A 乙: 株式会社B\n報酬: 月額 500,000 円（税別）\n支払: 翌月末"),
        ]
    }

    static let questions: [(q: String, expect: [String])] = [
        ("見積の合計はいくら？", ["1,284,000", "128万4"]),
        ("コーヒーのレシートの合計は？", ["1,300"]),
        ("福岡行きの飛行機は何時に出る？", ["8:10", "08:10", "8時10"]),
        ("泊まるホテルの名前は？", ["博多グリーンホテル"]),
        ("田中さんの見積の期限はいつ？", ["10/24", "10月24"]),
        ("勉強会のテーマは？", ["並行性"]),
        ("業務委託の報酬は月いくら？", ["500,000", "50万"]),
        ("TODO に何がある？", ["請求書"]),
        // ここから下は、上の 8 問で直したあとに足した問い（直す前の計測を残すため）
        ("帰りの便は何時に羽田に着く？", ["20:10"]),
        ("カフェラテはいくらだった？", ["580"]),
        ("見積の納期は？", ["11/30", "11月30"]),
        ("Foundation Models の資料のリンクは？", ["developer.apple.com"]),
        ("買い物リストに何がある？", ["牛乳"]),
    ]

    func testAskAccuracy() async throws {
        guard Asker.isAvailable else { throw XCTSkip("Apple Intelligence が使えない") }
        let items = Self.pocket()
        var ok = 0
        for (q, expect) in Self.questions {
            let answer: String
            do { answer = try await Asker.ask(q, items: items) { _ in } } catch { answer = "error \(error)" }
            let squash: (String) -> String = { $0.filter { !$0.isWhitespace } }
            let hit = expect.contains { squash(answer).contains(squash($0)) }
            if hit { ok += 1 }
            print("EVAL ask \(hit ? "ok" : "MISS") | \(q) | \(answer.replacingOccurrences(of: "\n", with: " "))")
        }
        print("EVAL ask \(ok)/\(Self.questions.count)")
    }

    /// 英語で聞いたら、英語で答えるか。英語のポケットに英語の問いを 5 つ。答えにかなが混ざったら外れ。
    func testAskEnglish() async throws {
        guard Asker.isAvailable else { throw XCTSkip("Apple Intelligence が使えない") }
        func file(_ title: String, _ text: String, kind: ItemKind = .file) -> Item {
            var i = Item(kind: kind, title: title, path: "/tmp/" + title)
            i.extractedText = text
            return i
        }
        let items: [Item] = [
            Item.text("Hi, this is Mark. Could you send me the signed contract by Friday? Thanks.")!,
            file("Invoice-1042.pdf", "INVOICE 1042\nAcme Inc.\nTotal due: $1,296.00\nDue date: November 11, 2026"),
            file("IMG_3001.HEIC", "Blue Bottle Coffee\nLatte 5.50\nCroissant 4.25\nTotal 12.25\nCash 20.00\nChange 7.75", kind: .image),
            file("itinerary.txt", "Nov 3 SFO 08:10 → SEA 10:05 AS1234\nHotel: Pike Street Inn\nNov 5 SEA 18:30 → SFO 20:40"),
        ]
        let questions: [(String, [String])] = [
            ("What is the invoice total?", ["1,296"]),
            ("How much was the coffee receipt total?", ["12.25"]),
            ("What time does the flight to SEA leave?", ["8:10", "08:10"]),
            ("What is the name of the hotel?", ["Pike Street"]),
            ("What does Mark need?", ["contract"]),
        ]
        var ok = 0
        for (q, expect) in questions {
            let answer: String
            do { answer = try await Asker.ask(q, items: items) { _ in } } catch { answer = "error \(error)" }
            let english = !answer.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
            let hit = english && expect.contains { answer.contains($0) }
            if hit { ok += 1 }
            print("EVAL ask-en \(hit ? "ok" : "MISS") | \(q) | \(answer.replacingOccurrences(of: "\n", with: " "))")
        }
        print("EVAL ask-en \(ok)/\(questions.count)")
        XCTAssertGreaterThanOrEqual(ok, 4, "英語の問いに英語で答えられていない")
    }
}
