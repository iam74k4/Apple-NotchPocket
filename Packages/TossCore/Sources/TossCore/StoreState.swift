import Foundation

/// App Store 版の状態を、購入記録から決める（StoreKit に依存しない計算だけ）。
/// 解除（full）があれば licensed、試用（trial）を受け取っていれば受け取った日から 14 日、どちらも無ければ notStarted。
/// 返金されて取り消された記録は数えない。
public enum StoreState {
    public struct Entitlement: Sendable, Equatable {
        public let productID: String
        public let purchaseDate: Date
        public let revoked: Bool

        public init(productID: String, purchaseDate: Date, revoked: Bool = false) {
            self.productID = productID
            self.purchaseDate = purchaseDate
            self.revoked = revoked
        }
    }

    /// localTrialStart: この Mac で試用を始めた日の控え。0 円の購入は記録に残らないことがあるので、控えも数える（早いほう）。
    public static func compute(_ entitlements: [Entitlement], trialID: String, fullID: String, localTrialStart: Date? = nil,
                               now: Date = Date(), calendar: Calendar = .current) -> Trial.State {
        let valid = entitlements.filter { !$0.revoked }
        if let full = valid.first(where: { $0.productID == fullID }) {
            return .licensed(License(name: "App Store", issuedAt: full.purchaseDate, raw: "appstore"))
        }
        let starts = valid.filter { $0.productID == trialID }.map(\.purchaseDate) + [localTrialStart].compactMap { $0 }
        guard let start = starts.min() else { return .notStarted }
        let left = Trial.daysLeft(since: start, now: now, calendar: calendar)
        return left > 0 ? .trial(daysLeft: left) : .expired
    }
}
