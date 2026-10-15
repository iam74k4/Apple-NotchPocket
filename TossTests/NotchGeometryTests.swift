import XCTest
@testable import Toss

final class NotchGeometryTests: XCTestCase {
    func testパネルの枠は翼と住人の分だけ広い() {
        let notch = CGRect(x: 656, y: 950, width: 200, height: 32)
        let frame = NotchGeometry.panelFrame(for: notch)
        XCTAssertEqual(frame.minX, 656 - 68 - 24)
        XCTAssertEqual(frame.width, 200 + (68 + 24) * 2)
        XCTAssertEqual(frame.maxY, 982, "上端は画面の上端のまま")
        XCTAssertEqual(frame.minY, 950 - 24 - 8 - 24)
    }

    func testポケットはノッチの下6ptに中央揃え() {
        let notch = CGRect(x: 656, y: 950, width: 200, height: 32)
        let frame = NotchGeometry.pocketFrame(below: notch, width: 470, height: 320)
        XCTAssertEqual(frame.midX, 756)
        XCTAssertEqual(frame.maxY, 944)
    }
}
