import XCTest
@testable import TossCore

final class DestinationsTests: XCTestCase {
    func test画像は変換が先頭で見えるのは3つ() {
        let s = Destinations.split(for: .image)
        XCTAssertEqual(s.visible.map(\.id), ["jpeg", "resize", "airdrop"])
        XCTAssertEqual(s.more.map(\.id), ["zip", "open", "reveal", "copy", "pin", "remove"])
    }

    func test提案があれば先頭に来るが他の順は変わらない() {
        let s = Destinations.split(for: .file, suggested: "zip")
        XCTAssertEqual(s.visible.map(\.id), ["zip", "airdrop", "open"])
    }

    func test受け取れない提案は無視する() {
        let s = Destinations.split(for: .text, suggested: "airdrop")
        XCTAssertEqual(s.visible.map(\.id), ["copy", "translate", "pin"])
    }

    func test文字が取り出せた画像は文字をコピーが先頭() {
        let s = Destinations.split(for: .image, hasText: true)
        XCTAssertEqual(s.visible.map(\.id), ["copyText", "jpeg", "resize"])
        let f = Destinations.split(for: .file, hasText: true)
        XCTAssertEqual(f.visible.map(\.id), ["airdrop", "copyText", "zip"])
    }

    func test期限があればリマインダーが主になる() {
        let s = Destinations.split(for: .text, hasDue: true)
        XCTAssertEqual(s.visible.map(\.id), ["reminder", "calendar", "copy"])
        let c = Destinations.split(for: .text, suggested: "copy", hasDue: true)
        XCTAssertEqual(c.visible.first?.id, "reminder", "提案が copy なら期限を優先")
        let z = Destinations.split(for: .file, suggested: "zip", hasDue: true)
        XCTAssertEqual(z.visible.map(\.id), ["zip", "airdrop", "reminder"], "はっきりした提案はそのまま")
    }

    func testリンクは開くが先頭でファイルは3番目() {
        XCTAssertEqual(Destinations.split(for: .url).visible.map(\.id), ["open", "copy", "translate"])
        XCTAssertEqual(Destinations.split(for: .file).visible.map(\.id), ["airdrop", "zip", "open"])
        XCTAssertEqual(Destinations.split(for: .url, suggested: "copy").visible.map(\.id), ["copy", "open", "translate"], "提案があればそれが先頭")
        XCTAssertFalse(Destinations.order(for: .text).contains(Destinations.open), "文は開けない")
    }

    func test古い保存の理解も読める() throws {
        let json = #"{"kind":"依頼","title":"見出し"}"#.data(using: .utf8)!
        let u = try JSONDecoder().decode(Understanding.self, from: json)
        XCTAssertEqual(u.facts, [])
        XCTAssertNil(u.dueDate)
    }

    func test行き先は受け取れる種類を持つ() {
        for kind in ItemKind.allCases {
            for d in Destinations.order(for: kind) {
                XCTAssertTrue(d.accepts.contains(kind), "\(d.id) は \(kind) を受け取れない")
            }
        }
    }

    func testメニューは主ボタンを含まず消すは最後の群だけ() {
        var reply = Item.text("伊藤です。明日 14 時に打ち合わせできますか？")!
        reply.understanding = Understanding(kind: "依頼 · 返事が要る", title: "打ち合わせの打診", draft: "はい", dueDate: Date().addingTimeInterval(86_400))
        let groups = Destinations.menu(for: reply, primary: Destinations.copyReply, isAction: true)
        let ids = groups.map { $0.map(\.id) }
        XCTAssertEqual(ids.count, 3)
        XCTAssertFalse(ids.flatMap { $0 }.contains("copyReply"), "主ボタンはメニューに出さない")
        XCTAssertEqual(ids[0], ["reminder", "calendar", "copy"], "リマインダーは主ボタンでなくメニューの 1 群")
        XCTAssertEqual(ids[1], ["translate", "pin", "markDone"])
        XCTAssertEqual(ids[2], ["remove"])
        XCTAssertEqual(ids.flatMap { $0 }.filter { $0 == "remove" }.count, 1)
    }

    func test済みにするはやることのときだけ() {
        let memo = Item.text("ただのメモ")!
        let groups = Destinations.menu(for: memo, primary: Destinations.copy, isAction: false)
        XCTAssertFalse(groups.flatMap { $0 }.contains(Destinations.markDone))
        XCTAssertEqual(groups.map { $0.map(\.id) }, [["translate", "pin"], ["remove"]], "コピーが主ボタンなら 1 群は空で、返さない")
    }

    func test訳があれば主ボタンが訳をコピーで翻訳は出ない() {
        var memo = Item.text("Hello")!
        memo.translated = "こんにちは"
        let groups = Destinations.menu(for: memo, primary: Destinations.translate, isAction: false)
        XCTAssertFalse(groups.flatMap { $0 }.contains(Destinations.translate))
        XCTAssertTrue(groups.flatMap { $0 }.contains(Destinations.copy))
    }

    func testファイルは送る系が1群に並ぶ() {
        var pdf = Item.file(path: "/tmp/見積.pdf")
        pdf.extractedText = "合計"
        let groups = Destinations.menu(for: pdf, primary: Destinations.airdrop, isAction: false)
        XCTAssertEqual(groups[0].map(\.id), ["copyText", "zip", "open", "reveal", "copy"])
        XCTAssertEqual(groups[1].map(\.id), ["pin"], "ファイルに翻訳は出ない")
    }
}
