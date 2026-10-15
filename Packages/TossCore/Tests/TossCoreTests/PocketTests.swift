import XCTest
@testable import TossCore

final class PocketTests: XCTestCase {
    func test新しい物が先頭に入る() {
        var p = Pocket()
        p.add(Item(kind: .text, title: "a"))
        p.add(Item(kind: .text, title: "b"))
        XCTAssertEqual(p.items.map(\.title), ["b", "a"])
    }

    func test50件を超えた古い物は過去に沈む() {
        var p = Pocket()
        for i in 0..<53 { p.add(Item(kind: .text, title: "\(i)")) }
        XCTAssertEqual(p.recent.count, 50)
        XCTAssertEqual(p.past.map(\.title), ["2", "1", "0"])
    }

    func testピン留めは古くても棚に見える() {
        var p = Pocket()
        p.add(Item(kind: .text, title: "pinned", pinned: true))
        for i in 0..<60 { p.add(Item(kind: .text, title: "\(i)")) }
        XCTAssertTrue(p.recent.contains { $0.title == "pinned" })
        XCTAssertEqual(p.recent.count, 51)
        XCTAssertEqual(p.past.count, 10)
    }

    func test過去から戻すと先頭に来る() {
        var p = Pocket()
        p.add(Item(kind: .text, title: "old"))
        for i in 0..<50 { p.add(Item(kind: .text, title: "\(i)")) }
        let old = p.past.first!
        p.bringBack(id: old.id)
        XCTAssertEqual(p.recent.first?.title, "old")
        XCTAssertEqual(p.past.count, 1)
    }

    func test過去の30日たった物は消えるがピン留めは残る() {
        var p = Pocket()
        let old = Date(timeIntervalSinceNow: -40 * 24 * 3600)
        p.add(Item(kind: .text, title: "pinned", createdAt: old, pinned: true))
        p.add(Item(kind: .text, title: "old", createdAt: old))
        for i in 0..<50 { p.add(Item(kind: .text, title: "\(i)")) }
        p.purge()
        XCTAssertTrue(p.items.contains { $0.title == "pinned" })
        XCTAssertFalse(p.items.contains { $0.title == "old" })
        XCTAssertEqual(p.count, 51)
    }

    func test押した行き先を数える() {
        var p = Pocket()
        p.pressed(destination: "airdrop")
        p.pressed(destination: "airdrop")
        XCTAssertEqual(p.pressCounts["airdrop"], 2)
    }

    func testテキストの見出しは先頭行の40文字() {
        let item = Item.text("田中です。見積の期限、金曜まで延ばせますか？木曜に更新版をもらえると助かります。よろしく。\n2 行目")
        XCTAssertEqual(item?.title, "田中です。見積の期限、金曜まで延ばせますか？木曜に更新版をもらえると助かります。…")
        XCTAssertEqual(Item.text("短い")?.title, "短い")
        XCTAssertNil(Item.text("   \n  "))
    }

    func test拡張子で画像とファイルを分ける() {
        XCTAssertEqual(Item.file(path: "/tmp/写真.HEIC").kind, .image)
        XCTAssertEqual(Item.file(path: "/tmp/提案書.pdf").kind, .file)
        XCTAssertEqual(Item.file(path: "/tmp/提案書.pdf", byteCount: 2_300_000).subtitle, "PDF · 2.3 MB")
    }

    /// テスト用の封。XOR で裏返すだけだが、平文がそのまま残らないことは確かめられる。
    struct FlipCipher: PocketCipher {
        func seal(_ plaintext: Data) throws -> Data { Data(plaintext.map { $0 ^ 0x5A }) }
        func open(_ sealed: Data) throws -> Data { Data(sealed.map { $0 ^ 0x5A }) }
    }

    func test封をして保存し平文は残らない() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("toss-test-\(UUID().uuidString)")
        let url = dir.appendingPathComponent("pocket.bin")
        let store = PocketStore(url: url, cipher: FlipCipher())
        _ = await store.add(Item(kind: .text, title: "secret-title", text: "secret-body"))
        let raw = try Data(contentsOf: url)
        XCTAssertNil(String(data: raw, encoding: .utf8)?.range(of: "secret-body"))
        let again = PocketStore(url: url, cipher: FlipCipher())
        let pocket = await again.snapshot()
        XCTAssertEqual(pocket.items.first?.text, "secret-body")
        let wrongKey = PocketStore(url: url, cipher: PlainCipher())
        let empty = await wrongKey.snapshot()
        XCTAssertTrue(empty.isEmpty, "開けなければ空のポケットから始める")
        try? FileManager.default.removeItem(at: dir)
    }

    func test旧版の平文JSONを取り込んで封をし直す() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("toss-test-\(UUID().uuidString)")
        let legacy = dir.appendingPathComponent("pocket.json")
        let plain = PocketStore(url: legacy)
        _ = await plain.add(Item(kind: .text, title: "old", text: "old"))
        let url = dir.appendingPathComponent("pocket.bin")
        let store = PocketStore(url: url, cipher: FlipCipher(), legacyURL: legacy)
        let pocket = await store.snapshot()
        XCTAssertEqual(pocket.items.map(\.title), ["old"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: legacy.path), "平文は消す")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        try? FileManager.default.removeItem(at: dir)
    }

    func test保存して読み直せる() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("toss-test-\(UUID().uuidString)/pocket.json")
        let store = PocketStore(url: url)
        _ = await store.add(Item(kind: .text, title: "x", text: "x"))
        let again = PocketStore(url: url)
        let pocket = await again.snapshot()
        XCTAssertEqual(pocket.items.map(\.title), ["x"])
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
