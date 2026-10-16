import Foundation
import StoreKit
import TossCore

/// App Store 版の購入。0 円の「14 日間の試用」（審査ガイドライン 3.1.1 の形）と、1,800 円の「Toss」（解除）。どちらも非消耗型。
/// 状態は端末の購入記録（Transaction.currentEntitlements）から毎回計算する。サーバーは要らない。
@MainActor
enum AppStorePurchases {
    static let trialID = "com.iam74k4.Toss.trial"
    static let fullID = "com.iam74k4.Toss.full"
    static var ids: [String] { [trialID, fullID] }

    /// 解除があれば licensed、試用があれば受け取った日から 14 日、どちらも無ければ notStarted。
    static func state(now: Date = Date()) async -> Trial.State {
        var entitlements: [StoreState.Entitlement] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result else { continue }
            entitlements.append(.init(productID: t.productID, purchaseDate: t.purchaseDate, revoked: t.revocationDate != nil))
        }
        return StoreState.compute(entitlements, trialID: trialID, fullID: fullID, now: now)
    }

    static func products() async throws -> [Product] {
        try await Product.products(for: ids).sorted { $0.price < $1.price }
    }

    /// 買う（試用は 0 円で受け取る）。済めば true。人が取り消したり保留になったりしたら false。
    static func purchase(_ id: String) async throws -> Bool {
        guard let product = try await Product.products(for: [id]).first else { return false }
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else { return false }
            await transaction.finish()
            return true
        default:
            return false
        }
    }

    /// 「購入を復元」。別の Mac で買った物を取り込む。
    static func restore() async throws {
        try await AppStore.sync()
    }

    /// 別の場所での購入、返金、家族の共有を拾う。起動中ずっと聞く。
    static func listen(_ onChange: @escaping @MainActor () -> Void) -> Task<Void, Never> {
        Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await MainActor.run { onChange() }
            }
        }
    }
}
