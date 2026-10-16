import Foundation
import Observation
import TossCore

/// 試用と鍵。インターネットには何も送らない。鍵は署名を公開鍵で確かめるだけ。
/// 試用の開始日は UserDefaults と Application Support の印の、早いほう。
@MainActor
@Observable
final class LicenseManager {
    static let shared = LicenseManager()

    private(set) var state: Trial.State
    var onChange: (() -> Void)?

    private static let keyDefaults = "licenseKey"
    private static let trialDefaults = "trialStartedAt"

    private init() {
        state = Self.compute()
    }

    /// 読める状態か。試用が終わっていれば、投げることとポケットは使えるが、読まない。
    var canRead: Bool {
        if case .expired = state { return false }
        return true
    }

    /// 設定やメニューに出す 1 行。
    var label: String {
        switch state {
        case .licensed(let l): return String(localized: "有効 · \(l.name)")
        case .trial(let d): return String(localized: "試用中 · 残り \(d) 日")
        case .expired: return String(localized: "試用は終わりました")
        }
    }

    /// ポケットの上に出す知らせ。試用の残りが 3 日以下か、終わったときだけ。
    var notice: String? {
        switch state {
        case .licensed: return nil
        case .trial(let d): return d <= 3 ? String(localized: "試用はあと \(d) 日。買い切り 1,800 円で続きます") : nil
        case .expired: return String(localized: "14 日が過ぎました。読むには鍵を入れてください。投げることはできます")
        }
    }

    func refresh() {
        let new = Self.compute()
        guard new != state else { return }
        state = new
        onChange?()
    }

    /// 鍵を入れる。通れば保存して、読める状態に戻る。
    func activate(_ key: String) throws {
        let license = try LicenseVerifier.verify(key, publicKey: LicensePublicKey.data)
        UserDefaults.standard.set(license.raw, forKey: Self.keyDefaults)
        refresh()
    }

    func deactivate() {
        UserDefaults.standard.removeObject(forKey: Self.keyDefaults)
        refresh()
    }

    private static func compute() -> Trial.State {
        var license: License?
        if let raw = UserDefaults.standard.string(forKey: keyDefaults) {
            license = try? LicenseVerifier.verify(raw, publicKey: LicensePublicKey.data)
        }
        return Trial.state(license: license, trialStart: trialStart(), now: Date())
    }

    private static func markerURL() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Toss", isDirectory: true).appendingPathComponent(".trial")
    }

    /// 試用の開始日。なければ今日を書く。
    private static func trialStart() -> Date {
        let defaults = UserDefaults.standard.object(forKey: trialDefaults) as? Date
        let marker = (try? String(contentsOf: markerURL(), encoding: .utf8)).flatMap { TimeInterval($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .map { Date(timeIntervalSince1970: $0) }
        let start = [defaults, marker].compactMap { $0 }.min() ?? Date()
        if defaults == nil { UserDefaults.standard.set(start, forKey: trialDefaults) }
        if marker == nil {
            try? FileManager.default.createDirectory(at: markerURL().deletingLastPathComponent(), withIntermediateDirectories: true)
            try? String(start.timeIntervalSince1970).write(to: markerURL(), atomically: true, encoding: .utf8)
        }
        return start
    }
}
