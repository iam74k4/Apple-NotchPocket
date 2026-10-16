import CryptoKit
import Foundation

/// 買い切りのライセンス。鍵は端末の外に何も送らずに検証する（Ed25519 の署名を、アプリに埋めた公開鍵で確かめる）。
/// 形: `TOSS1.<base64url(JSON)>.<base64url(署名)>`。JSON は {"n": 名前, "i": 発行日, "v": 1}。
public struct License: Equatable, Sendable {
    public let name: String
    public let issuedAt: Date
    public let raw: String

    public init(name: String, issuedAt: Date, raw: String) {
        self.name = name
        self.issuedAt = issuedAt
        self.raw = raw
    }
}

public enum LicenseError: Error, Equatable {
    case malformed
    case badSignature
}

public enum LicenseVerifier {
    public static let prefix = "TOSS1"

    struct Payload: Codable {
        var n: String
        var i: String
        var v: Int
    }

    /// 鍵の文字列を検証して License を返す。空白や改行は無視する。
    public static func verify(_ key: String, publicKey: Data) throws -> License {
        let compact = key.filter { !$0.isWhitespace }
        let parts = compact.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts[0] == prefix,
              let payload = Self.base64urlDecode(parts[1]), let signature = Self.base64urlDecode(parts[2]) else {
            throw LicenseError.malformed
        }
        guard let pub = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
              pub.isValidSignature(signature, for: payload) else {
            throw LicenseError.badSignature
        }
        guard let p = try? JSONDecoder().decode(Payload.self, from: payload), p.v == 1 else { throw LicenseError.malformed }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        guard let issued = f.date(from: p.i) else { throw LicenseError.malformed }
        return License(name: p.n, issuedAt: issued, raw: compact)
    }

    /// 発行側（tools/license）。秘密鍵で署名して鍵の文字列を作る。
    public static func issue(name: String, issuedAt: Date, privateKey: Data) throws -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate]
        f.timeZone = .current
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let payload = try encoder.encode(Payload(n: name, i: f.string(from: issuedAt), v: 1))
        let key = try Curve25519.Signing.PrivateKey(rawRepresentation: privateKey)
        let signature = try key.signature(for: payload)
        return [prefix, base64url(payload), base64url(signature)].joined(separator: ".")
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64urlDecode(_ s: String) -> Data? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        return Data(base64Encoded: b)
    }
}

/// 14 日の試用。始めた日から数える。鍵があれば試用は関係ない。
public enum Trial {
    public static let days = 14

    public enum State: Equatable, Sendable {
        case licensed(License)
        case trial(daysLeft: Int)
        case expired
        /// 試用をまだ始めていない（App Store 版。0 円の「14 日間の試用」を受け取ると始まる）
        case notStarted
    }

    /// 残り日数。始めた日は 14、翌日は 13 … 14 日目の終わりで 0。負にはならない。
    public static func daysLeft(since start: Date, now: Date, calendar: Calendar = .current) -> Int {
        let s = calendar.startOfDay(for: start), n = calendar.startOfDay(for: now)
        let elapsed = calendar.dateComponents([.day], from: s, to: n).day ?? 0
        return max(0, days - elapsed)
    }

    /// 試用を始める前でも読める件数（App Store 版）。最初の 1 分で「読む」を見てもらう。試用は 0 円の購入で始まるので、それより前に価値を見せる
    public static let freeReads = 3

    /// 読めるか。購入済みと試用中は読める。まだ始めていなければ、最初の freeReads 件だけ。終わったら読まない（投げることは続けられる）。
    public static func canRead(_ state: State, freeReadsUsed: Int) -> Bool {
        switch state {
        case .licensed, .trial: return true
        case .notStarted: return freeReadsUsed < freeReads
        case .expired: return false
        }
    }

    public static func state(license: License?, trialStart: Date, now: Date, calendar: Calendar = .current) -> State {
        if let license { return .licensed(license) }
        let left = daysLeft(since: trialStart, now: now, calendar: calendar)
        return left > 0 ? .trial(daysLeft: left) : .expired
    }
}
