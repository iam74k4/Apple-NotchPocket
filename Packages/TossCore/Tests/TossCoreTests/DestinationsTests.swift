import XCTest
@testable import TossCore

final class DestinationsTests: XCTestCase {
    func test画像は変換が先頭で見えるのは3つ() {
        let s = Destinations.split(for: .image)
        XCTAssertEqual(s.visible.map(\.id), ["jpeg", "resize", "airdrop"])
        XCTAssertEqual(s.more.map(\.id), ["zip", "reveal", "copy", "pin", "remove"])
    }

    func test提案があれば先頭に来るが他の順は変わらない() {
        let s = Destinations.split(for: .file, suggested: "zip")
        XCTAssertEqual(s.visible.map(\.id), ["zip", "airdrop", "reveal"])
    }

    func test受け取れない提案は無視する() {
        let s = Destinations.split(for: .text, suggested: "airdrop")
        XCTAssertEqual(s.visible.map(\.id), ["copy", "translate", "pin"])
    }

    func test行き先は受け取れる種類を持つ() {
        for kind in ItemKind.allCases {
            for d in Destinations.order(for: kind) {
                XCTAssertTrue(d.accepts.contains(kind), "\(d.id) は \(kind) を受け取れない")
            }
        }
    }
}
