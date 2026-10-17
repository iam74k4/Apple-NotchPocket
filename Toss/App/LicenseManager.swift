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
    private static let freeReadsDefaults = "freeReadsUsed"

    /// 試用を始める前に読んだ件数（App Store 版。最初の Trial.freeReads 件は試用なしで読む）
    private(set) var freeReadsUsed = UserDefaults.standard.integer(forKey: LicenseManager.freeReadsDefaults)
    /// 解除の値段（App Store の表示のまま。国ごとに違う）。読み込む前と直販版は 1,800 円
    private(set) var fullPrice: String?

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

    /// 解除の値段を App Store から読む。読めるまで、refresh のたびに取り直す
    private func loadPrice() {
        guard Self.usesAppStore, fullPrice == nil, !loadingPrice else { return }
        loadingPrice = true
        Task { [weak self] in
            let price = try? await AppStorePurchases.products().first { $0.id == AppStorePurchases.fullID }?.displayPrice
            guard let self else { return }
            loadingPrice = false
            guard let price else { return }
            fullPrice = price
            onChange?()
        }
    }
    private var loadingPrice = false

    /// 知らせに書く値段。App Store 版は App Store の表示の値段だけ（読めていなければ nil。国ごとに違うので決め打ちしない）
    var priceText: String? { Self.usesAppStore ? fullPrice : (fullPrice ?? String(localized: "1,800 円")) }

    /// 試用を始める前に読んだ件数のうち、いま読んでいる途中の物（読み始めと数えるまでの間に、4 件目を読み始めないように）
    private var pendingFreeReads = 0

    /// 1 件読む前に呼ぶ。読んでよければ true。試用前は無料の残りを先に押さえる
    func reserveRead() -> Bool {
        if case .notStarted = state {
            guard freeReadsUsed + pendingFreeReads < Trial.freeReads else { return false }
            pendingFreeReads += 1
            return true
        }
        return canRead
    }

    /// 読み終えたら呼ぶ。読めたときだけ数える（読めなかった分は押さえを戻す）
    func finishRead(succeeded: Bool) {
        guard pendingFreeReads > 0 else { return }
        pendingFreeReads -= 1
        if succeeded { noteRead() }
    }

    /// 読んだ 1 件を数える。試用を始める前だけ。無料の分を使い切ったら、知らせを出し直す
    func noteRead() {
        guard case .notStarted = state else { return }
        freeReadsUsed += 1
        UserDefaults.standard.set(freeReadsUsed, forKey: Self.freeReadsDefaults)
        if freeReadsUsed == Trial.freeReads { onChange?() }
    }

    /// 読めないときに知らせる文（聞こうとしたとき）
    var blockedMessage: String {
        switch state {
        case .notStarted: return String(localized: "続きは 14 日間の無料試用で読めます。設定の「試用を始める」から")
        default: return Self.usesAppStore ? String(localized: "試用が終わりました。購入すると聞けます") : String(localized: "試用が終わりました。鍵を入れると聞けます")
        }
    }

    /// 読める状態か。試用が終わった、まだ始めていないなら、投げることとポケットは使えるが、読まない。
    var canRead: Bool { Trial.canRead(state, freeReadsUsed: freeReadsUsed) }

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
        case .trial(let d):
            guard d <= 3 else { return nil }
            if let price = priceText { return String(localized: "試用はあと \(d) 日。買い切り \(price) で続きます") }
            return String(localized: "試用はあと \(d) 日。買い切りの購入で続きます")
        case .expired: return Self.usesAppStore
            ? String(localized: "14 日が過ぎました。読むには NotchPocket を購入してください。投げることはできます")
            : String(localized: "14 日が過ぎました。読むには鍵を入れてください。投げることはできます")
        // 最初の 3 件は黙って読む。使い切ったら、試用の中身（無料、終わると何が止まるか、続ける値段）を先に知らせる（審査ガイドライン 3.1.1）
        case .notStarted:
            guard freeReadsUsed >= Trial.freeReads else { return nil }
            if let price = priceText {
                return String(localized: "無料で読むのは最初の 3 件まで。14 日間の無料試用で続きを読めます。試用が終わると読むことと聞くことは止まり、続けるには \(price)（買い切り）です")
            }
            return String(localized: "無料で読むのは最初の 3 件まで。14 日間の無料試用で続きを読めます。試用が終わると読むことと聞くことは止まり、続けるには買い切りの購入が要ります")
        }
    }

    /// 知らせのボタンの言葉
    var actionTitle: String {
        guard Self.usesAppStore else { return String(localized: "鍵を入れる") }
        if case .notStarted = state { return String(localized: "試用を始める") }
        return String(localized: "購入する")
    }

    func refresh() {
        loadPrice()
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
        AppPaths.support.appendingPathComponent(".trial")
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
