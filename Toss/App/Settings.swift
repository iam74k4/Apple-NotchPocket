import Foundation
import TossCore

/// 設定は 1 画面。値は UserDefaults。
enum SettingsKey {
    static let slam = "slamSensitivity"       // SlamSensitivity.rawValue
    static let resident = "residentEnabled"   // Bool（既定 true）
    static let glyphs = "wingGlyphs"          // Bool（既定 true）
    static let residentIdleSeconds = "residentIdleSeconds" // Double（既定 600）
}

enum AppSettings {
    static var slam: SlamSensitivity {
        get { SlamSensitivity(rawValue: UserDefaults.standard.string(forKey: SettingsKey.slam) ?? "") ?? .medium }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: SettingsKey.slam) }
    }
    static var resident: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKey.resident) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.resident) }
    }
    static var glyphs: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKey.glyphs) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.glyphs) }
    }
    static var residentIdleSeconds: TimeInterval {
        get { UserDefaults.standard.object(forKey: SettingsKey.residentIdleSeconds) as? Double ?? 600 }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.residentIdleSeconds) }
    }
}
