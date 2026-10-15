import AppKit

/// 手応え。トラックパッドの触覚と、小さな音。どちらも設定で消せる。
///
/// 触覚は Force Touch トラックパッドに指が触れている間しか出ない（OS の仕様）。マウスでは出ないので、
/// マウスの人には音と動きだけが手応えになる。
@MainActor
enum Feedback {
    private static let pop: NSSound? = {
        let s = NSSound(named: "Pop")
        s?.volume = 0.35
        return s
    }()

    private static func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern, after delay: Duration = .zero) {
        guard AppSettings.haptics else { return }
        if delay == .zero {
            NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
        } else {
            Task {
                try? await Task.sleep(for: delay)
                NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
            }
        }
    }

    /// ドラッグがノッチの口に乗った。軽い「コツ」
    static func hover() {
        tap(.alignment)
    }

    /// 呑み込んだ。「きゅっ」と「ぷくっ」の 2 拍
    static func gulp() {
        tap(.levelChange)
        tap(.generic, after: .milliseconds(130))
        if AppSettings.sound { pop?.stop(); pop?.play() }
    }

    /// 叩いた。一段深い 1 拍
    static func slam() {
        tap(.levelChange)
    }

    /// 開いた（クリック、キー）
    static func open() {
        tap(.generic)
    }
}
