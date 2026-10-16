import SwiftUI
import XCTest
import TossCore
@testable import Toss

/// ポケットを画像に描き出す（画面を撮れないときの見た目の確認用）。build/shots/snapshot-*.png に書く。
/// `make snapshot` で回す。
@MainActor
final class PocketSnapshotTests: XCTestCase {
    static func sampleItems(now: Date = Date()) -> [Item] {
        let cal = Calendar.current
        func at(days: Int, hour: Int, minute: Int = 0) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)!
        }
        var request = Item.text("伊藤です。明日の 14 時に御社で打ち合わせをお願いできますか？")!
        request.understanding = Understanding(kind: "依頼 · 返事が要る", title: "伊藤さんから、明日 14 時の打ち合わせの打診",
                                              suggestedDestination: "reminder", draft: "伊藤さん、明日の 14 時で大丈夫です。お待ちしています。",
                                              facts: [Fact(label: "日時", value: "明日 14 時"), Fact(label: "場所", value: "御社")], dueDate: at(days: 1, hour: 14))
        var quote = Item(kind: .file, title: "見積書.pdf", path: "/tmp/見積書.pdf", byteCount: 182_000)
        quote.understanding = Understanding(kind: "書類", title: "見積書 · 合計 1,284,000 円、納期 11/30",
                                            facts: [Fact(label: "合計", value: "1,284,000 円"), Fact(label: "納期", value: "11/30")],
                                            summary: "Web サイト改修の見積。税込で 1,284,000 円。")
        quote.extractedText = "見積書 合計金額: 1,284,000 円"
        var bill = Item.text("斎藤です。請求書の宛名を直して、今日の 17 時までに再送いただけますか。")!
        bill.understanding = Understanding(kind: "依頼 · 返事が要る", title: "斎藤さんから、請求書の再送のお願い",
                                           facts: [Fact(label: "期限", value: "今日 17 時")], dueDate: at(days: 0, hour: 17))
        var receipt = Item(kind: .image, title: "IMG_0412.HEIC", path: "/tmp/IMG_0412.HEIC", byteCount: 2_400_000)
        receipt.understanding = Understanding(kind: "画像", title: "COFFEE & CO のレシート",
                                              facts: [Fact(label: "合計", value: "1,300"), Fact(label: "日付", value: "10/16")])
        receipt.extractedText = "合計 1,300"
        return [request, bill, quote, receipt]
    }

    func render(_ model: PocketModel, name: String) throws {
        model.visible = true
        let view = PocketView(model: model).environment(\.colorScheme, .dark).background(Color(white: 0.12))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            XCTFail("描けなかった"); return
        }
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try png.write(to: dir.appendingPathComponent("snapshot-\(name).png"))
        print("SNAPSHOT \(name) \(Int(image.size.width))x\(Int(image.size.height))")
    }

    /// 行だけを並べる（画像への描き出しはスクロールの中身を描けないため）
    func testRows() throws {
        let model = PocketModel()
        model.items = Self.sampleItems()
        model.visible = true
        let view = VStack(spacing: 5) {
            UpcomingStrip(model: model)
            ForEach(model.items) { PocketRow(item: $0, model: model) }
        }
        .padding(12).frame(width: PocketModel.width).background(Color(white: 0.08)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { XCTFail("描けなかった"); return }
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/shots")
        try png.write(to: dir.appendingPathComponent("snapshot-rows.png"))
        print("SNAPSHOT rows \(Int(image.size.width))x\(Int(image.size.height))")
    }

    func testPocketWithUpcoming() throws {
        let model = PocketModel()
        model.items = Self.sampleItems()
        try render(model, name: "pocket")
    }

    func testPocketWithAnswerAndNotice() throws {
        let model = PocketModel()
        model.items = Self.sampleItems()
        model.answer = .init(question: "見積の合計はいくら？", text: "合計は 1,284,000 円です。", done: true)
        model.licenseNotice = "試用はあと 3 日。買い切り 1,800 円で続きます"
        model.intelligence = .notEnabled
        try render(model, name: "pocket-answer")
    }

    /// 英語のランディング用（-testLanguage en で回す）。英語の中身のポケット
    func testRowsEnglish() throws {
        let cal = Calendar.current, now = Date()
        func at(days: Int, hour: Int) -> Date { cal.date(bySettingHour: hour, minute: 0, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)! }
        var request = Item.text("Hi, this is Mark. Could you send me the signed contract by Friday? Thanks.")!
        request.understanding = Understanding(kind: "依頼 · 返事が要る", title: "Mark asks for the signed contract by Friday",
                                              suggestedDestination: "reminder", draft: "Hi Mark, sure, I'll send the signed contract by Friday.",
                                              facts: [Fact(label: "From", value: "Mark"), Fact(label: "Due", value: "Friday")], dueDate: at(days: 1, hour: 17))
        var invoice = Item(kind: .file, title: "Invoice-1042.pdf", path: "/tmp/Invoice-1042.pdf", byteCount: 96_000)
        invoice.understanding = Understanding(kind: "書類", title: "Invoice 1042 · total $1,296.00, due 11/11",
                                              facts: [Fact(label: "合計", value: "$1,296.00"), Fact(label: "Bill to", value: "Acme Inc.")],
                                              summary: "Invoice from Acme for October, due November 11.", dueDate: at(days: 26, hour: 9))
        invoice.extractedText = "Total $1,296.00"
        var receipt = Item(kind: .image, title: "IMG_3001.HEIC", path: "/tmp/IMG_3001.HEIC", byteCount: 2_100_000)
        receipt.understanding = Understanding(kind: "画像", title: "Blue Bottle Coffee receipt",
                                              facts: [Fact(label: "合計", value: "12.25"), Fact(label: "Date", value: "10/15")])
        receipt.extractedText = "Total 12.25"
        var maintenance = Item.text("The server maintenance is scheduled for today at 10 PM. Expect about 15 minutes of downtime.")!
        maintenance.understanding = Understanding(kind: "情報", title: "Server maintenance tonight at 10 PM",
                                                  facts: [Fact(label: "Duration", value: "15 minutes")], dueDate: at(days: 0, hour: 22))
        let model = PocketModel()
        model.items = [request, maintenance, invoice, receipt]
        model.visible = true
        let view = VStack(spacing: 5) {
            UpcomingStrip(model: model)
            ForEach(model.items) { PocketRow(item: $0, model: model) }
        }
        .padding(12).frame(width: PocketModel.width).background(Color(white: 0.08)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { XCTFail("描けなかった"); return }
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/shots")
        try png.write(to: dir.appendingPathComponent("snapshot-rows-english.png"))
        print("SNAPSHOT rows-english \(Int(image.size.width))x\(Int(image.size.height))")
    }

}
