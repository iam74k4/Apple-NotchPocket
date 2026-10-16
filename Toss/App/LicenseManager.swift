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

    /// App Store 版（ビルド設定 APPSTORE）は StoreKit の購入で、直販版は鍵と端末の試用で決める。
#if APPSTORE
    static let usesAppStore = true
#else
    static let usesAppStore = false
#endif
    private var updates: Task<Void, Never>?

    private init() {
        state = Self.usesAppStore ? .notStarted : Self.compute()
        if Self.usesAppStore {
            updates = AppStorePurchases.listen { [weak self] in self?.refresh() }
            refresh()
        }
    }

    /// 読める状態か。試用が終わった、まだ始めていないなら、投げることとポケットは使えるが、読まない。
    var canRead: Bool {
        switch state {
        case .expired, .notStarted: return false
        case .licensed, .trial: return true
        }
    }

    /// 設定やメニューに出す 1 行。
    var label: String {
        switch state {
        case .licensed(let l): return String(localized: "有効 · \(l.name)")
        case .trial(let d): return String(localized: "試用中 · 残り \(d) 日")
        case .expired: return String(localized: "試用は終わりました")
        case .notStarted: return String(localized: "試用をまだ始めていません")
        }
    }

    /// ポケットの上に出す知らせ。試用の残りが 3 日以下か、終わったときだけ。
    var notice: String? {
        switch state {
        case .licensed: return nil
        case .trial(let d): return d <= 3 ? String(localized: "試用はあと \(d) 日。買い切り 1,800 円で続きます") : nil
        case .expired: return Self.usesAppStore
            ? String(localized: "14 日が過ぎました。読むには Toss を購入してください。投げることはできます")
            : String(localized: "14 日が過ぎました。読むには鍵を入れてください。投げることはできます")
        case .notStarted: return String(localized: "14 日間の試用を始めると、投げた物を読みます（無料）")
        }
    }

    /// 知らせのボタンの言葉
    var actionTitle: String {
        guard Self.usesAppStore else { return String(localized: "鍵を入れる") }
        if case .notStarted = state { return String(localized: "試用を始める") }
        return String(localized: "購入する")
    }

    func refresh() {
        if Self.usesAppStore {
            Task {
                let new = await AppStorePurchases.state(localTrialStart: Self.trialStart(createIfMissing: false))
                apply(new)
            }
            return
        }
        apply(Self.compute())
    }

    /// App Store 版で、0 円の「14 日間の試用」を受け取った日を控える（購入の記録が残らなくても試用が始まる）。
    func recordTrialStart(_ date: Date) {
        _ = Self.trialStart(createIfMissing: true, preferred: date)
        refresh()
    }

    private func apply(_ new: Trial.State) {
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

    /// 試用の開始日。直販版は無ければ今日を書く。App Store 版は試用を始めるまで書かない（createIfMissing: false なら nil）。
    private static func trialStart() -> Date { trialStart(createIfMissing: true) ?? Date() }

    private static func trialStart(createIfMissing: Bool, preferred: Date? = nil) -> Date? {
        let defaults = UserDefaults.standard.object(forKey: trialDefaults) as? Date
        let marker = (try? String(contentsOf: markerURL(), encoding: .utf8)).flatMap { TimeInterval($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .map { Date(timeIntervalSince1970: $0) }
        guard let start = ([defaults, marker, preferred].compactMap { $0 }.min()) ?? (createIfMissing ? Date() : nil) else { return nil }
        if defaults == nil { UserDefaults.standard.set(start, forKey: trialDefaults) }
        if marker == nil {
            try? FileManager.default.createDirectory(at: markerURL().deletingLastPathComponent(), withIntermediateDirectories: true)
            try? String(start.timeIntervalSince1970).write(to: markerURL(), atomically: true, encoding: .utf8)
        }
        return start
    }
}
