import Foundation
import TossCore

/// 設定は 1 画面。値は UserDefaults。
enum SettingsKey {
    static let slam = "slamSensitivity"       // SlamSensitivity.rawValue
    static let resident = "residentEnabled"   // Bool（既定 true）
    static let glyphs = "wingGlyphs"          // Bool（既定 true）
    static let residentIdleSeconds = "residentIdleSeconds" // Double（既定 600）
    static let sound = "soundEnabled"             // Bool（既定 true。呑み込む音）
    static let haptics = "hapticsEnabled"         // Bool（既定 true。トラックパッドの触覚）
    static let swipe = "swipeEnabled"             // Bool（既定 true。二本指で引いて開く）
    static let hotKeyCode = "hotKeyCode"          // Int（既定 Space）
    static let hotKeyModifiers = "hotKeyModifiers" // Int（Carbon。既定 ⌃⌥）
    static let hotKeyLabel = "hotKeyLabel"        // String（既定 ⌃ ⌥ Space）
    static let slamThreshold = "slamThreshold"    // Double（較正した値。なければ 1.0）
    static let firstRunShown = "firstRunShown"   // Bool。案内を閉じたか、一度投げたら true
    static let firstThrowDone = "firstThrowDone" // Bool。最初の 1 回だけポケットを自動で開く
}

enum AppSettings {
    /// 設定が変わったら Coordinator が読み直す
    static let didChange = UserDefaults.didChangeNotification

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
    static var swipe: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKey.swipe) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.swipe) }
    }
    static var haptics: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKey.haptics) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.haptics) }
    }
    static var sound: Bool {
        get { UserDefaults.standard.object(forKey: SettingsKey.sound) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.sound) }
    }
    static var hotKeyCode: UInt32 {
        get { UInt32(UserDefaults.standard.object(forKey: SettingsKey.hotKeyCode) as? Int ?? 49) }
        set { UserDefaults.standard.set(Int(newValue), forKey: SettingsKey.hotKeyCode) }
    }
    static var hotKeyModifiers: UInt32 {
        get { UInt32(UserDefaults.standard.object(forKey: SettingsKey.hotKeyModifiers) as? Int ?? Int(HotKey.controlOption)) }
        set { UserDefaults.standard.set(Int(newValue), forKey: SettingsKey.hotKeyModifiers) }
    }
    static var hotKeyLabel: String {
        get { UserDefaults.standard.string(forKey: SettingsKey.hotKeyLabel) ?? "⌃ ⌥ Space" }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.hotKeyLabel) }
    }
    static var slamThreshold: Double {
        get { UserDefaults.standard.object(forKey: SettingsKey.slamThreshold) as? Double ?? 1.0 }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.slamThreshold) }
    }
    static var firstRunShown: Bool {
        get { UserDefaults.standard.bool(forKey: SettingsKey.firstRunShown) }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.firstRunShown) }
    }
    static var firstThrowDone: Bool {
        get { UserDefaults.standard.bool(forKey: SettingsKey.firstThrowDone) }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.firstThrowDone) }
    }
    static var residentIdleSeconds: TimeInterval {
        get { UserDefaults.standard.object(forKey: SettingsKey.residentIdleSeconds) as? Double ?? 600 }
        set { UserDefaults.standard.set(newValue, forKey: SettingsKey.residentIdleSeconds) }
    }
}
