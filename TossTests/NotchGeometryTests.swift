import XCTest
@testable import Toss

final class NotchGeometryTests: XCTestCase {
    func testパネルの枠は翼と住人の分だけ広い() {
        let notch = CGRect(x: 656, y: 950, width: 200, height: 32)
        let frame = NotchGeometry.panelFrame(for: notch)
        XCTAssertEqual(frame.minX, 616)
        XCTAssertEqual(frame.width, 280)
        XCTAssertEqual(frame.maxY, 982)
        XCTAssertEqual(frame.minY, 950 - 24 - 8)
    }

    func testポケットはノッチの下6ptに中央揃え() {
        let notch = CGRect(x: 656, y: 950, width: 200, height: 32)
        let frame = NotchGeometry.pocketFrame(below: notch, width: 470, height: 320)
        XCTAssertEqual(frame.midX, 756)
        XCTAssertEqual(frame.maxY, 944)
    }
}
