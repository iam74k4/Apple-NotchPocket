import XCTest
@testable import TossCore

final class SlamDetectorTests: XCTestCase {
    // ノッチの下端が y = 1000、x は 700〜900。
    let target = SlamDetector.Target(minX: 700, maxX: 900, bottomY: 1000)
    let detector = SlamDetector()

    func test速く上向きに横切ると叩いたことになる() {
        let a = SlamDetector.Sample(x: 790, y: 940, time: 10.000)
        let b = SlamDetector.Sample(x: 800, y: 1010, time: 10.030) // 70pt / 30ms = 2.3 pt/ms
        XCTAssertTrue(detector.isSlam(from: a, to: b, target: target))
    }

    func testゆっくり乗せても何も起きない() {
        let a = SlamDetector.Sample(x: 790, y: 990, time: 10.000)
        let b = SlamDetector.Sample(x: 800, y: 1002, time: 10.100) // 12pt / 100ms = 0.12 pt/ms
        XCTAssertFalse(detector.isSlam(from: a, to: b, target: target))
    }

    func test的の外を横切っても叩いたことにならない() {
        let a = SlamDetector.Sample(x: 200, y: 940, time: 10.000)
        let b = SlamDetector.Sample(x: 210, y: 1010, time: 10.030)
        XCTAssertFalse(detector.isSlam(from: a, to: b, target: target))
    }

    func test下向きは数えない() {
        let a = SlamDetector.Sample(x: 800, y: 1010, time: 10.000)
        let b = SlamDetector.Sample(x: 800, y: 940, time: 10.030)
        XCTAssertFalse(detector.isSlam(from: a, to: b, target: target))
    }

    func test間が空きすぎた2点は見ない() {
        let a = SlamDetector.Sample(x: 790, y: 940, time: 10.000)
        let b = SlamDetector.Sample(x: 800, y: 1010, time: 10.500)
        XCTAssertFalse(detector.isSlam(from: a, to: b, target: target))
    }

    func test横切る点のxは補間で決まる() {
        // 遊び 24 の外側から、ちょうど遊びの内側へ斜めに入る
        let a = SlamDetector.Sample(x: 660, y: 980, time: 10.000)
        let b = SlamDetector.Sample(x: 700, y: 1020, time: 10.020) // 横切る点は x = 680 → 700 - 24 = 676 以上なので的の中
        XCTAssertTrue(detector.isSlam(from: a, to: b, target: target))
    }

    func test感度オフは閾値がない() {
        XCTAssertNil(SlamSensitivity.off.threshold)
        XCTAssertEqual(SlamSensitivity.medium.threshold, 1.0)
    }
}
