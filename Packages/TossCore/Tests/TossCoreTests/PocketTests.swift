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

/// 鍵を取り違えても、ポケットを上書きして失わない。
final class PocketStoreSafetyTests: XCTestCase {
    /// 1 バイトずらすだけの「鍵」。違う鍵では開けない
    struct ShiftCipher: PocketCipher {
        let shift: UInt8
        struct Wrong: Error {}
        func seal(_ p: Data) throws -> Data { Data([shift]) + Data(p.map { $0 &+ shift }) }
        func open(_ s: Data) throws -> Data {
            guard s.first == shift else { throw Wrong() }
            return Data(s.dropFirst().map { $0 &- shift })
        }
    }

    func dir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func test違う鍵で開いても前の保存は残り正しい鍵で戻る() async throws {
        let d = try dir(), url = d.appendingPathComponent("pocket.bin")
        let right = ShiftCipher(shift: 7), wrong = ShiftCipher(shift: 9)
        let first = PocketStore(url: url, cipher: right)
        _ = await first.add(Item.text("大事なメモ")!)

        // 鍵束が使えず、別の鍵で起動した
        let second = PocketStore(url: url, cipher: wrong)
        let aside = await second.setAside
        XCTAssertNotNil(aside, "開けない保存は退避する")
        let secondItems = await second.snapshot().items
        XCTAssertTrue(secondItems.isEmpty)
        _ = await second.add(Item.text("その間のメモ")!)
        XCTAssertTrue(FileManager.default.fileExists(atPath: aside!.path), "退避した物は消さない")

        // 正しい鍵で起動し直すと、退避した保存を取り込む。その間の保存は今度は退避される
        let third = PocketStore(url: url, cipher: right)
        let titles = await third.snapshot().items.map(\.title)
        XCTAssertTrue(titles.contains("大事なメモ"))
        let restored = await third.restoredCount
        XCTAssertEqual(restored, 1)
        let names = try FileManager.default.contentsOfDirectory(atPath: d.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("pocket.restored-") })
        XCTAssertTrue(names.contains { $0.hasPrefix("pocket.unreadable-") }, "その間の保存も残っている")
    }

    func test封のない保存も読める() async throws {
        let d = try dir(), url = d.appendingPathComponent("pocket.bin")
        let plain = PocketStore(url: url, cipher: PlainCipher())
        _ = await plain.add(Item.text("平文で保存された")!)
        let sealed = PocketStore(url: url, cipher: ShiftCipher(shift: 3))
        let first = await sealed.snapshot().items.first?.title
        let aside = await sealed.setAside
        XCTAssertEqual(first, "平文で保存された")
        XCTAssertNil(aside)
    }
}


final class PocketRestoreTests: XCTestCase {
    func test消した物は元の場所に戻る() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        let a = Item.text("一番古い", now: t0)!, b = Item.text("真ん中", now: t0.addingTimeInterval(60))!, c = Item.text("新しい", now: t0.addingTimeInterval(120))!
        var p = Pocket()
        p.add(a); p.add(b); p.add(c)
        p.remove(id: b.id)
        XCTAssertEqual(p.items.map(\.title), ["新しい", "一番古い"])
        p.restore(b)
        XCTAssertEqual(p.items.map(\.title), ["新しい", "真ん中", "一番古い"])
        p.restore(b)
        XCTAssertEqual(p.count, 3, "二度戻しても増えない")
    }
}


final class PocketStoreMergeTests: XCTestCase {
    func test取り込んだ古い物は時刻の順に入る() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-merge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let url = d.appendingPathComponent("pocket.bin")
        let key = PocketStoreSafetyTests.ShiftCipher(shift: 5)
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        let first = PocketStore(url: url, cipher: key)
        _ = await first.add(Item.text("古い", now: t0)!)
        // 鍵束が使えない起動（アプリは封をせずに保存する）。前の保存は退避され、新しい物を投げた
        let outage = PocketStore(url: url, cipher: PlainCipher())
        _ = await outage.add(Item.text("新しい", now: t0.addingTimeInterval(3600))!)
        // 鍵が戻った起動。封のない保存も読め、退避した古い保存は時刻の順に戻る
        let back = PocketStore(url: url, cipher: key)
        let titles = await back.snapshot().items.map(\.title)
        XCTAssertEqual(titles, ["新しい", "古い"], "新しい物が上、古い物が下")
        let restored = await back.restoredCount
        XCTAssertEqual(restored, 1)
    }

    func test読めない保存がある起動では上書きしない() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-ro-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let url = d.appendingPathComponent("pocket.bin")
        let store = PocketStore(url: url, cipher: PlainCipher())
        _ = await store.add(Item.text("大事")!)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: url.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path) }
        let blocked = PocketStore(url: url, cipher: PlainCipher())
        let readOnly = await blocked.isReadOnly
        XCTAssertTrue(readOnly)
        _ = await blocked.add(Item.text("上書きしない")!)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
        let after = PocketStore(url: url, cipher: PlainCipher())
        let titles = await after.snapshot().items.map(\.title)
        XCTAssertEqual(titles, ["大事"])
    }
}


final class PocketDuplicateTests: XCTestCase {
    func test同じ物は二度入らず先頭に戻る() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-dup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let store = PocketStore(url: d.appendingPathComponent("pocket.bin"))
        let t0 = Date(timeIntervalSince1970: 2_000_000)
        _ = await store.receive(Item.file(path: "/tmp/見積書.pdf", now: t0), now: t0)
        _ = await store.receive(Item.text("メモ", now: t0.addingTimeInterval(10))!, now: t0.addingTimeInterval(10))
        let again = await store.receive(Item.file(path: "/tmp/見積書.pdf", now: t0.addingTimeInterval(20)), now: t0.addingTimeInterval(20))
        XCTAssertFalse(again.added)
        XCTAssertEqual(again.pocket.items.map(\.title), ["見積書.pdf", "メモ"], "増えずに先頭へ")
        let text = await store.receive(Item.text("メモ")!)
        XCTAssertFalse(text.added)
        let other = await store.receive(Item.text("別のメモ")!)
        XCTAssertTrue(other.added)
        XCTAssertEqual(other.pocket.count, 3)
    }
}


final class PocketModifyTests: XCTestCase {
    func test読み終わりとピン留めが重なっても両方残る() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-mod-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let store = PocketStore(url: d.appendingPathComponent("pocket.bin"))
        let item = Item.text("来週の火曜に打ち合わせ")!
        _ = await store.add(item)
        // 読んでいる間に、人がピン留めした
        _ = await store.modify(id: item.id) { $0.pinned = true }
        // 読み終わった（読み始めた時の古い写しは使わない）
        let reading = Understanding(kind: "依頼", title: "打ち合わせ")
        let pocket = await store.modify(id: item.id) { $0.understanding = reading }
        let saved = try XCTUnwrap(pocket.item(id: item.id))
        XCTAssertTrue(saved.pinned, "ピン留めが消えない")
        XCTAssertEqual(saved.understanding?.title, "打ち合わせ", "読みも残る")
    }
}


final class PocketReceiveRefreshTests: XCTestCase {
    func test同じ場所の別の中身は読み直す() async throws {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("toss-refresh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        let store = PocketStore(url: d.appendingPathComponent("pocket.bin"))
        var first = Item.file(path: "/tmp/invoice.pdf", byteCount: 100)
        first.bookmark = Data([1])
        _ = await store.receive(first)
        _ = await store.modify(id: first.id) { $0.understanding = Understanding(kind: "書類", title: "古い請求書") }
        var second = Item.file(path: "/tmp/invoice.pdf", byteCount: 200)
        second.bookmark = Data([2])
        let r = await store.receive(second)
        XCTAssertFalse(r.added)
        XCTAssertTrue(r.needsReading)
        XCTAssertEqual(r.item.id, first.id, "行は増えない")
        XCTAssertNil(r.item.understanding, "古い読みは捨てる")
        XCTAssertEqual(r.item.bookmark, Data([2]), "新しい覚え方に替える")
        let same = await store.receive(Item.file(path: "/tmp/invoice.pdf", byteCount: 200))
        XCTAssertFalse(same.needsReading)
    }
}
