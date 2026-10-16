import Foundation
import OSLog

/// 製品名は NotchPocket（2026-10-17 に Toss から変えた）。コードの中の呼び名は Toss のまま。
/// 旧名で使っていた保存場所、設定、鍵束の鍵は、最初の起動で新しい名前の側へ引き継ぐ。
enum AppPaths {
    static let productName = "NotchPocket"
    static let legacyFolder = "Toss"
    static let legacyBundleID = "com.iam74k4.Toss"

    /// ~/Library/Application Support/NotchPocket。旧名のフォルダがあれば、最初に一度だけ移す
    static var support: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let current = base.appendingPathComponent(productName, isDirectory: true)
        let legacy = base.appendingPathComponent(legacyFolder, isDirectory: true)
        let fm = FileManager.default
        if !fm.fileExists(atPath: current.path), fm.fileExists(atPath: legacy.path) {
            if (try? fm.moveItem(at: legacy, to: current)) == nil {
                // 移せなければ旧名の場所をそのまま使う（消さない）
                return legacy
            }
            Logger(subsystem: "com.iam74k4.NotchPocket", category: "migrate").notice("moved support folder from Toss")
        }
        return current
    }

    /// 旧名の設定（UserDefaults）を、まだ無い物だけ写す。一度だけ
    static func migrateDefaults() {
        let defaults = UserDefaults.standard
        guard Bundle.main.bundleIdentifier != legacyBundleID, !defaults.bool(forKey: "migratedFromToss") else { return }
        defaults.set(true, forKey: "migratedFromToss")
        guard let old = defaults.persistentDomain(forName: legacyBundleID) else { return }
        var copied = 0
        for (key, value) in old where defaults.object(forKey: key) == nil && !key.hasPrefix("NS") && !key.hasPrefix("Apple") {
            defaults.set(value, forKey: key)
            copied += 1
        }
        Logger(subsystem: "com.iam74k4.NotchPocket", category: "migrate").notice("copied \(copied, privacy: .public) settings from Toss")
    }
}
