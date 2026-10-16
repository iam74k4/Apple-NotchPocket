import XCTest
import TossCore
@testable import Toss

/// 投げたファイルを、動かしても名前を変えても追えるか。書き出しが上書きしないか。一時フォルダだけを使う。
@MainActor
final class FileAccessTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("toss-files-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sub"), withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func makeItem(_ name: String) throws -> Item {
        let url = dir.appendingPathComponent(name)
        try Data("toss".utf8).write(to: url)
        var item = Item.file(path: url.path, byteCount: 4)
        item.bookmark = FileAccess.bookmark(for: url)
        XCTAssertNotNil(item.bookmark)
        return item
    }

    func test動かして名前を変えても追える() throws {
        let item = try makeItem("見積書.pdf")
        let moved = dir.appendingPathComponent("sub/見積書_最終.pdf")
        try FileManager.default.moveItem(atPath: item.path!, toPath: moved.path)
        let ready = try XCTUnwrap(FileAccess.prepare(item))
        XCTAssertEqual(URL(fileURLWithPath: ready.path!).resolvingSymlinksInPath().path, moved.resolvingSymlinksInPath().path)
        XCTAssertEqual(ready.title, "見積書_最終.pdf", "名前を変えたら見出しも変わる")
    }

    func test消えたファイルは見つからない() throws {
        let item = try makeItem("消える.txt")
        try FileManager.default.removeItem(atPath: item.path!)
        XCTAssertNil(FileAccess.prepare(item))
    }

    func testブックマークのない古い項目は覚え直す() throws {
        let url = dir.appendingPathComponent("古い.txt")
        try Data("old".utf8).write(to: url)
        let old = Item.file(path: url.path)
        let ready = try XCTUnwrap(FileAccess.prepare(old))
        XCTAssertNotNil(ready.bookmark)
        XCTAssertNil(FileAccess.prepare(Item.file(path: dir.appendingPathComponent("無い.txt").path)))
    }

    func test書き出しは上書きしない() throws {
        let src = dir.appendingPathComponent("photo.png")
        try Data("png".utf8).write(to: src)
        let first = try XCTUnwrap(FileAccess.write(near: src, name: "photo", ext: "jpg") { (try? Data("1".utf8).write(to: $0)) != nil })
        let second = try XCTUnwrap(FileAccess.write(near: src, name: "photo", ext: "jpg") { (try? Data("2".utf8).write(to: $0)) != nil })
        XCTAssertEqual(first.url.lastPathComponent, "photo.jpg")
        XCTAssertEqual(second.url.lastPathComponent, "photo 2.jpg")
        XCTAssertFalse(first.inDownloads)
        XCTAssertEqual(try String(contentsOf: first.url, encoding: .utf8), "1", "先に書いた物はそのまま")
    }

    func test文の項目はそのまま() {
        let text = Item.text("メモ")!
        XCTAssertEqual(FileAccess.prepare(text), text)
    }
}

/// モデルが読めなかったときの規則だけの読み
final class PlainReadingTests: XCTestCase {
    func test依頼の文は依頼で期限と決まった返事が付く() {
        let item = Item.text("佐藤です。来週の火曜 15 時までに見積を送っていただけますか？")!
        let u = FoundationModelsUnderstander.plainReading(item, body: item.text!)
        XCTAssertTrue(u.kind.hasPrefix("依頼"))
        XCTAssertNotNil(u.dueDate)
        XCTAssertEqual(u.dueHasTime, true)
        XCTAssertEqual(u.draft, "佐藤さん、ご連絡ありがとうございます。確認して、お返事します。")
    }

    func testファイルは書類で金額が付き過ぎた日付は期限にしない() {
        var item = Item.file(path: "/tmp/レシート.pdf")
        item.extractedText = "2025/1/5\nカフェラテ 580\n合計 1,300\nお釣り 700"
        let u = FoundationModelsUnderstander.plainReading(item, body: item.extractedText!)
        XCTAssertEqual(u.kind, "書類")
        XCTAssertEqual(u.title, "レシート")
        XCTAssertEqual(u.facts.first?.value, "1,300")
        XCTAssertNil(u.dueDate)
    }
}
