import Foundation
import Testing
@testable import TossCore

struct StoreStateTests {
    let trial = "com.iam74k4.Toss.trial", full = "com.iam74k4.Toss.full"
    let cal = Calendar(identifier: .gregorian)
    let day: Date = {
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 16; c.hour = 10
        return Calendar(identifier: .gregorian).date(from: c)!
    }()

    @Test func nothingBoughtIsNotStarted() {
        #expect(StoreState.compute([], trialID: trial, fullID: full, now: day, calendar: cal) == .notStarted)
    }

    @Test func trialRunsFourteenDays() {
        let e = [StoreState.Entitlement(productID: trial, purchaseDate: day)]
        #expect(StoreState.compute(e, trialID: trial, fullID: full, now: day, calendar: cal) == .trial(daysLeft: 14))
        #expect(StoreState.compute(e, trialID: trial, fullID: full, now: cal.date(byAdding: .day, value: 13, to: day)!, calendar: cal) == .trial(daysLeft: 1))
        #expect(StoreState.compute(e, trialID: trial, fullID: full, now: cal.date(byAdding: .day, value: 14, to: day)!, calendar: cal) == .expired)
    }

    @Test func fullUnlockWinsOverTrial() {
        let e = [StoreState.Entitlement(productID: trial, purchaseDate: day),
                 StoreState.Entitlement(productID: full, purchaseDate: cal.date(byAdding: .day, value: 20, to: day)!)]
        guard case .licensed = StoreState.compute(e, trialID: trial, fullID: full, now: cal.date(byAdding: .day, value: 40, to: day)!, calendar: cal) else {
            Issue.record("解除があれば licensed"); return
        }
    }

    @Test func localTrialStartCountsWhenNoTransaction() {
        #expect(StoreState.compute([], trialID: trial, fullID: full, localTrialStart: day, now: day, calendar: cal) == .trial(daysLeft: 14))
        let later = cal.date(byAdding: .day, value: 5, to: day)!
        let e = [StoreState.Entitlement(productID: trial, purchaseDate: later)]
        #expect(StoreState.compute(e, trialID: trial, fullID: full, localTrialStart: day, now: later, calendar: cal) == .trial(daysLeft: 9), "早いほうから数える")
    }

    @Test func refundedUnlockDoesNotCount() {
        let e = [StoreState.Entitlement(productID: trial, purchaseDate: day),
                 StoreState.Entitlement(productID: full, purchaseDate: day, revoked: true)]
        #expect(StoreState.compute(e, trialID: trial, fullID: full, now: cal.date(byAdding: .day, value: 30, to: day)!, calendar: cal) == .expired)
    }

    @Test func freeReadsBeforeTheTrial() {
        #expect(Trial.canRead(.notStarted, freeReadsUsed: 0))
        #expect(Trial.canRead(.notStarted, freeReadsUsed: Trial.freeReads - 1))
        #expect(!Trial.canRead(.notStarted, freeReadsUsed: Trial.freeReads), "最初の 3 件を読んだら、試用を始めるまで読まない")
        #expect(Trial.canRead(.trial(daysLeft: 3), freeReadsUsed: 99), "試用中は数えない")
        #expect(!Trial.canRead(.expired, freeReadsUsed: 0), "試用が終わったら、無料の分は戻らない")
        #expect(Trial.canRead(.licensed(License(name: "App Store", issuedAt: day, raw: "appstore")), freeReadsUsed: 99))
    }
}
