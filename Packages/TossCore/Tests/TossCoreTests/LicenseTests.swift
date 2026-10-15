import CryptoKit
import Foundation
import Testing
@testable import TossCore

struct LicenseTests {
    let key = Curve25519.Signing.PrivateKey()
    var pub: Data { key.publicKey.rawRepresentation }
    let day: Date = {
        var c = DateComponents(); c.year = 2026; c.month = 10; c.day = 16
        return Calendar(identifier: .gregorian).date(from: c)!
    }()

    @Test func issuedKeyVerifies() throws {
        let raw = try LicenseVerifier.issue(name: "山田 太郎", issuedAt: day, privateKey: key.rawRepresentation)
        #expect(raw.hasPrefix("TOSS1."))
        let license = try LicenseVerifier.verify("  " + raw + "\n", publicKey: pub)
        #expect(license.name == "山田 太郎")
        #expect(Calendar(identifier: .gregorian).isDate(license.issuedAt, inSameDayAs: day))
    }

    @Test func tamperedOrForeignKeyFails() throws {
        let raw = try LicenseVerifier.issue(name: "a@example.com", issuedAt: day, privateKey: key.rawRepresentation)
        var parts = raw.split(separator: ".").map(String.init)
        // 名前を書き換える
        let payload = try JSONEncoder().encode(LicenseVerifier.Payload(n: "b@example.com", i: "2026-10-16", v: 1))
        parts[1] = LicenseVerifier.base64url(payload)
        let forged = parts.joined(separator: ".")
        #expect(throws: LicenseError.badSignature) { try LicenseVerifier.verify(forged, publicKey: pub) }
        // 別の公開鍵
        let other = Curve25519.Signing.PrivateKey().publicKey.rawRepresentation
        #expect(throws: LicenseError.badSignature) { try LicenseVerifier.verify(raw, publicKey: other) }
        // 形が違う
        #expect(throws: LicenseError.malformed) { try LicenseVerifier.verify("TOSS1.abc", publicKey: pub) }
        #expect(throws: LicenseError.malformed) { try LicenseVerifier.verify("", publicKey: pub) }
    }

    @Test func trialCountsDownFromFourteen() {
        let cal = Calendar(identifier: .gregorian)
        #expect(Trial.daysLeft(since: day, now: day, calendar: cal) == 14)
        #expect(Trial.daysLeft(since: day, now: cal.date(byAdding: .day, value: 13, to: day)!, calendar: cal) == 1)
        #expect(Trial.daysLeft(since: day, now: cal.date(byAdding: .day, value: 14, to: day)!, calendar: cal) == 0)
        #expect(Trial.daysLeft(since: day, now: cal.date(byAdding: .day, value: 40, to: day)!, calendar: cal) == 0)
        #expect(Trial.state(license: nil, trialStart: day, now: day, calendar: cal) == .trial(daysLeft: 14))
        #expect(Trial.state(license: nil, trialStart: day, now: cal.date(byAdding: .day, value: 20, to: day)!, calendar: cal) == .expired)
        let l = License(name: "x", issuedAt: day, raw: "TOSS1.a.b")
        #expect(Trial.state(license: l, trialStart: day, now: cal.date(byAdding: .day, value: 400, to: day)!, calendar: cal) == .licensed(l))
    }
}
