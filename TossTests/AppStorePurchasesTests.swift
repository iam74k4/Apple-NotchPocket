import StoreKit
import StoreKitTest
import XCTest
import TossCore
@testable import Toss

/// App Store 版の購入を、手元の StoreKit で確かめる（App Store Connect は要らない）。署名したビルドで回す（make test-store）。
/// 状態の計算は TossCore の StoreStateTests で確かめる。手元の StoreKit は ad-hoc 署名だと購入記録を返さないため、ここは値段と購入の完了まで。
@MainActor
final class AppStorePurchasesTests: XCTestCase {
    var session: SKTestSession!

    override func setUp() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/Toss.storekit")
        session = try SKTestSession(contentsOf: url)
        session.disableDialogs = true
        session.clearTransactions()
    }

    func test値段が並び試用と購入が通る() async throws {
        let products = try await AppStorePurchases.products()
        XCTAssertEqual(products.map(\.id), [AppStorePurchases.trialID, AppStorePurchases.fullID], "安い順（試用、解除）")
        XCTAssertEqual(products.map(\.displayPrice), ["¥0", "¥1,800"])
        print("STORE prices \(products.map(\.displayPrice))")
        let trial = try await AppStorePurchases.purchase(AppStorePurchases.trialID)
        XCTAssertTrue(trial, "0 円の試用を受け取れる")
        let full = try await AppStorePurchases.purchase(AppStorePurchases.fullID)
        XCTAssertTrue(full, "1,800 円で解除できる")
    }
}
