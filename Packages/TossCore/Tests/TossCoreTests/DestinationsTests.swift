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
}
