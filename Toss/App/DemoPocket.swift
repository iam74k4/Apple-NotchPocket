import Foundation
import TossCore

/// デモモード（TOSS_DEMO=1 で起動）。本物のポケットや鍵束に触らず、見本の項目で画面を出す。
/// 見た目の確かめと、App Store・ランディング用の画面を撮るため。読み取り済みの状態で入れる（モデルを待たない）。
enum DemoPocket {
    static var isOn: Bool { ProcessInfo.processInfo.environment["TOSS_DEMO"] != nil }

    /// 保存先は一時フォルダ。毎回まっさらから始める
    static func storeURL() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("toss-demo", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("pocket.bin")
    }

    /// 見本。表示の言語に合わせる。日時は今から数える
    static func items(now: Date = Date(), english: Bool) -> [Item] {
        let cal = Calendar.current
        func at(_ days: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)!
        }
        func made(_ minutesAgo: Double) -> Date { now.addingTimeInterval(-minutesAgo * 60) }
        func text(_ body: String, _ minutesAgo: Double, _ u: Understanding) -> Item {
            var i = Item.text(body, now: made(minutesAgo))!
            i.understanding = u
            return i
        }
        func file(_ name: String, _ kind: ItemKind, _ bytes: Int64, _ minutesAgo: Double, _ extracted: String, _ u: Understanding) -> Item {
            var i = Item(kind: kind, title: name, path: "/tmp/toss-demo/\(name)", byteCount: bytes, createdAt: made(minutesAgo))
            i.extractedText = extracted
            i.understanding = u
            return i
        }
        func timed(_ u: Understanding, _ t: Bool) -> Understanding { var u = u; u.dueHasTime = t; return u }

        if english {
            return [
                text("Hi, this is Mark. Could you send me the signed contract by Friday? Thanks.", 3,
                     timed(Understanding(kind: "依頼 · 返事が要る", title: "Mark needs the signed contract by Friday",
                                         draft: "Hi Mark, sure, I'll send the signed contract by Friday.",
                                         facts: [Fact(label: "From", value: "Mark"), Fact(label: "Due", value: "Friday")], dueDate: at(1, 17)), true)),
                file("Invoice-1042.pdf", .file, 96_000, 20, "Total $1,296.00",
                     timed(Understanding(kind: "書類", title: "Invoice 1042 from Acme",
                                         facts: [Fact(label: "合計", value: "$1,296.00"), Fact(label: "Bill to", value: "Acme Inc.")],
                                         summary: "Invoice for October, due November 11.", dueDate: at(6, 9)), false)),
                text("Team offsite: Thursday 10:00 at the Shibuya office. Bring your laptop.", 45,
                     timed(Understanding(kind: "情報", title: "Team offsite Thursday 10:00",
                                         facts: [Fact(label: "Place", value: "Shibuya office")], dueDate: at(2, 10)), true)),
                file("IMG_3001.HEIC", .image, 2_100_000, 90, "Total 12.25",
                     Understanding(kind: "画像", title: "Blue Bottle Coffee receipt",
                                   facts: [Fact(label: "合計", value: "12.25"), Fact(label: "Date", value: "10/15")])),
                {
                    var i = Item.url(URL(string: "https://developer.apple.com/documentation/foundationmodels")!, now: made(130))
                    i.understanding = Understanding(kind: "リンク", title: "Foundation Models · developer.apple.com",
                                                    facts: [Fact(label: "サイト", value: "developer.apple.com")])
                    return i
                }(),
            ]
        }
        return [
            text("田中です。見積の期限、金曜まで延ばせますか？木曜に更新版をもらえると助かります。", 3,
                 timed(Understanding(kind: "依頼 · 返事が要る", title: "田中さんから、見積の期限を金曜に延ばす相談",
                                     draft: "田中さん、金曜までで問題ありません。木曜に更新版をお送りします。",
                                     facts: [Fact(label: "相手", value: "田中さん"), Fact(label: "期限", value: "金曜")], dueDate: at(1, 17)), true)),
            file("請求書_2026-10.pdf", .file, 182_000, 20, "ご請求金額 ¥88,000",
                 timed(Understanding(kind: "書類", title: "株式会社トス 10 月分の請求書",
                                     facts: [Fact(label: "合計", value: "¥88,000"), Fact(label: "期限", value: "11/30")],
                                     summary: "10 月分の業務委託料。支払期限は 11 月 30 日。", dueDate: at(6, 9)), false)),
            text("社内勉強会のお知らせ。木曜 10 時から本社 3F で、テーマは Swift の並行性です。", 45,
                 timed(Understanding(kind: "情報", title: "社内勉強会 木曜 10:00",
                                     facts: [Fact(label: "場所", value: "本社 3F")], dueDate: at(2, 10)), true)),
            file("IMG_0412.HEIC", .image, 2_400_000, 90, "合計 1,300",
                 Understanding(kind: "画像", title: "COFFEE & CO のレシート",
                               facts: [Fact(label: "合計", value: "1,300"), Fact(label: "日付", value: "10/15")])),
            {
                var i = Item.url(URL(string: "https://developer.apple.com/documentation/foundationmodels")!, now: made(130))
                i.understanding = Understanding(kind: "リンク", title: "Foundation Models · developer.apple.com",
                                                facts: [Fact(label: "サイト", value: "developer.apple.com")])
                return i
            }(),
        ]
    }
}
