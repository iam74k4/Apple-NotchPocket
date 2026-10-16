import SwiftUI
import XCTest
import TossCore
@testable import Toss

/// ポケットを画像に描き出す（画面を撮れないときの見た目の確認用）。build/shots/snapshot-*.png に書く。
/// `make snapshot` で回す。英語は -testLanguage en で回す。
@MainActor
final class PocketSnapshotTests: XCTestCase {
    static func at(days: Int, hour: Int, minute: Int = 0, now: Date = Date()) -> Date {
        let cal = Calendar.current
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(byAdding: .day, value: days, to: now)!)!
    }

    /// やること 4 つ（返事、期限切れ、支払い、予定）と、投げた物 2 つ（PDF、リンク）
    static func sampleItems(english: Bool = false) -> [Item] {
        func understood(_ item: Item, _ u: Understanding, timed: Bool? = nil) -> Item {
            var item = item
            var u = u
            u.dueHasTime = timed
            item.understanding = u
            return item
        }
        if english {
            return [
                understood(Item.text("Hi, this is Mark. Could you send me the signed contract by Friday? Thanks.")!,
                           Understanding(kind: "依頼 · 返事が要る", title: "Mark asks for the signed contract",
                                         draft: "Hi Mark, sure. I'll send the signed contract by Friday.", dueDate: at(days: 3, hour: 17)), timed: true),
                understood(Item.text("Reminder: the expense report was due yesterday.")!,
                           Understanding(kind: "情報", title: "Submit the expense report", dueDate: at(days: -1, hour: 0)), timed: false),
                understood(Item(kind: .file, title: "Invoice-1042.pdf", path: "/tmp/Invoice-1042.pdf", byteCount: 96_000),
                           Understanding(kind: "書類", title: "Invoice 1042 from Acme", facts: [Fact(label: "合計", value: "$1,296.00")],
                                         summary: "Invoice from Acme for October.", dueDate: at(days: 6, hour: 0)), timed: false),
                understood(Item.text("Design review on Tuesday at 2 PM in Room 4B.")!,
                           Understanding(kind: "情報", title: "Design review", facts: [Fact(label: "Location", value: "Room 4B")],
                                         dueDate: at(days: 2, hour: 14)), timed: true),
                understood(Item(kind: .file, title: "Q3-report.pdf", path: "/tmp/Q3-report.pdf", byteCount: 2_100_000),
                           Understanding(kind: "書類", title: "Q3 report", summary: "Revenue up 12% on the quarter, mostly from renewals.")),
                Item.url(URL(string: "https://developer.apple.com/documentation/foundationmodels")!),
            ]
        }
        return [
            understood(Item.text("伊藤です。来週の火曜 14 時に御社で打ち合わせをお願いできますか？")!,
                       Understanding(kind: "依頼 · 返事が要る", title: "伊藤さんからの打診",
                                     suggestedDestination: "reminder", draft: "はい、来週の火曜 14 時にお待ちしています。当日はよろしくお願いします。",
                                     facts: [Fact(label: "日時", value: "来週の火曜 14 時"), Fact(label: "場所", value: "御社")], dueDate: at(days: 4, hour: 14)), timed: true),
            understood(Item.text("経費精算の締め切りは昨日です。")!,
                       Understanding(kind: "情報", title: "経費精算を出す", dueDate: at(days: -1, hour: 0)), timed: false),
            understood(Item(kind: .file, title: "請求書_2026-10.pdf", path: "/tmp/請求書_2026-10.pdf", byteCount: 182_000),
                       Understanding(kind: "書類", title: "サーバー代の請求書", facts: [Fact(label: "合計", value: "¥12,000")],
                                     summary: "10 月分のサーバー代。", dueDate: at(days: 7, hour: 0)), timed: false),
            understood(Item.text("社内勉強会: 10/21 14:00〜 会場は 3F 会議室")!,
                       Understanding(kind: "情報", title: "社内勉強会", facts: [Fact(label: "会場", value: "3F 会議室")],
                                     dueDate: at(days: 4, hour: 14)), timed: true),
            understood(Item(kind: .file, title: "見積書.pdf", path: "/tmp/見積書.pdf", byteCount: 182_000),
                       Understanding(kind: "書類", title: "見積書 · Web サイト改修", summary: "税込で 1,284,000 円、納期 11/30。")),
            Item.url(URL(string: "https://developer.apple.com/documentation/foundationmodels")!),
        ]
    }

    func write(_ view: some View, name: String) throws {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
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

    /// ポケットの並び（画像への描き出しはスクロールの中身を描けないので、同じ部品を縦に並べる）
    func rows(_ model: PocketModel) -> some View {
        let actions = model.actions, rest = model.rest
        return VStack(alignment: .leading, spacing: 4) {
            SectionLabel(title: "やること", count: actions.count)
            ForEach(actions) { PocketRow(item: $0.item, action: $0, model: model) }
            SectionLabel(title: "投げた物", count: rest.count).padding(.top, 6)
            ForEach(rest) { PocketRow(item: $0, action: nil, model: model) }
        }
        .padding(12).frame(width: PocketModel.width).background(Color(white: 0.08))
    }

    func model(english: Bool = false) -> PocketModel {
        let model = PocketModel()
        model.items = Self.sampleItems(english: english)
        model.visible = true
        model.prepareForOpen()
        return model
    }

    func testRows() throws {
        let model = model()
        XCTAssertEqual(model.actions.count, 4)
        XCTAssertEqual(model.selectedID, model.actions.first?.id, "開いたときはやることの先頭を選ぶ")
        try write(rows(model), name: "rows")
    }

    func testRowsEnglish() throws {
        try write(rows(model(english: true)), name: "rows-english")
    }

    func testPocketWithAnswerAndNotice() throws {
        let model = PocketModel()
        model.visible = true
        model.answer = .init(question: "見積の合計はいくら？", text: "見積の合計は 1,284,000 円（税込）です。", done: true)
        model.question = "見積の合計はいくら？"
        model.licenseNotice = "試用はあと 3 日。買い切り 1,800 円で続きます"
        model.toast = "返事をコピーしました。⌘V で貼り付け · 済みにしました"
        model.offerUndo()
        try write(PocketView(model: model).background(Color(white: 0.12)), name: "pocket-answer")
    }

    func testEmptyPocket() throws {
        let model = PocketModel()
        model.visible = true
        try write(PocketView(model: model).background(Color(white: 0.12)), name: "pocket-empty")
    }
}
