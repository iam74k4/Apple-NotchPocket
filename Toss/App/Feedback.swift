import AppKit

/// 手応え。トラックパッドの触覚と、小さな音。音は設定で消せる。
@MainActor
enum Feedback {
    private static let pop: NSSound? = {
        let s = NSSound(named: "Pop")
        s?.volume = 0.35
        return s
    }()

    /// ドラッグがノッチに乗った
    static func hover() {
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// 呑み込んだ
    static func gulp() {
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        if AppSettings.sound { pop?.stop(); pop?.play() }
    }

    /// 開いた（クリック、スラム、キー）
    static func open() {
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
}
