import Security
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
        XCTAssertNotNil(trial, "0 円の試用を受け取れる")
        let full = try await AppStorePurchases.purchase(AppStorePurchases.fullID)
        XCTAssertNotNil(full, "1,800 円で解除できる")
    }

    /// 購入記録の読み直し。ad-hoc 署名では空になるので、Apple Development で署名したときだけ確かめる。
    /// 0 円の試用は手元の StoreKit では記録に残らない（id 0）ので、受け取った日の控えで試用が始まることも見る
    func test購入記録から状態が進む() async throws {
        try XCTSkipUnless((try? SecurityScopedCheck.isDeveloperSigned()) == true, "Apple Development で署名したビルドでだけ")
        var state = await AppStorePurchases.state()
        XCTAssertEqual(state, .notStarted)
        let trialPurchase = try await AppStorePurchases.purchase(AppStorePurchases.trialID)
        let trialDate = try XCTUnwrap(trialPurchase)
        state = await AppStorePurchases.state(localTrialStart: trialDate)
        print("STORE after trial: \(state)")
        XCTAssertEqual(state, .trial(daysLeft: 14))
        _ = try await AppStorePurchases.purchase(AppStorePurchases.fullID)
        state = await AppStorePurchases.state(localTrialStart: trialDate)
        print("STORE after full: \(state)")
        guard case .licensed = state else { return XCTFail("解除のあとは licensed: \(state)") }
    }
}

/// 自分（テストの host アプリ）が Apple Development で署名されているか。
enum SecurityScopedCheck {
    static func isDeveloperSigned() throws -> Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
              let dict = info as? [String: Any], let certs = dict[kSecCodeInfoCertificates as String] as? [SecCertificate], let leaf = certs.first else { return false }
        let name = SecCertificateCopySubjectSummary(leaf) as String? ?? ""
        return name.hasPrefix("Apple Development")
    }
}
