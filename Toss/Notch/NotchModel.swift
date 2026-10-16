import SwiftUI

/// ノッチの描画の状態。文字は持たない。
@MainActor
@Observable
final class NotchModel {
    enum Halo { case none, flash, thinking, mic }
    enum Mood { case idle, surprised, munch, think, happy, sleepy, sleep, dizzy }

    var hardwareWidth: CGFloat = 200
    var hardwareHeight: CGFloat = 32
    var hasNotch = true
    /// いまの操作スペースがフルスクリーンのアプリで、メニューバーが隠れている。周りが真っ黒なので、常時の光とグリフと住人を控える
    var menuBarHidden = false
    var wingWidth: CGFloat { tabs.isEmpty ? NotchGeometry.wingWidth : NotchGeometry.wideWingWidth }

    /// ポケットに入っている物の数（左の翼の tray を出すかどうかだけに使う）
    var itemCount = 0
    /// 「やること」の数。右の翼に出す数字はこれだけ
    var todoCount = 0
    /// 期限を過ぎた「やること」があるか。数字をオレンジにする（ポケットの期限切れの日付と同じ色）
    var overdue = false
    var showGlyphs = true
    /// 仕舞ったウインドウのタブ（左の翼）。新しい物が先頭。
    struct Tab: Identifiable, Equatable {
        let id: CGWindowID
        let icon: NSImage?
        let name: String
        static func == (a: Tab, b: Tab) -> Bool { a.id == b.id }
    }
    var tabs: [Tab] = []
    var onRestoreTab: ((CGWindowID) -> Void)?
    var onCloseTab: ((CGWindowID) -> Void)?
    var onRestoreAllTabs: (() -> Void)?

    /// 机のどこかでドラッグが始まっている（ドラッグ用ペーストボードの changeCount で検知）
    var dragging = false
    /// ドラッグがノッチの上に乗っている
    var hovering = false
    /// ドラッグ中に的が薄く光る
    var armed: Bool { dragging || hovering }
    var flash = false
    var thinking = 0
    var micLive = false

    var gulpScale = CGSize(width: 1, height: 1)
    /// クリックで押し込んでいる間
    var pressed = false
    /// 数字が弾む合図（読み終えて「やること」が増えたときだけ）
    var countBump = false

    var residentVisible = false
    var residentMood: Mood = .idle
    var pupil: CGPoint = .zero
    /// 22 時から 6 時は寝る
    var night = false
    /// 12 件を超えると眠い
    var full = false
    /// まばたき（TimelineView が切り替える）
    var blink = false

    /// 何もないときの顔。夜なら寝る、満腹なら眠い、ドラッグ中はびっくり。
    var restingMood: Mood {
        if dragging { return .surprised }
        if night { return .sleep }
        if full { return .sleepy }
        return .idle
    }

    /// 一時的な表情を出して、終わったら元の顔に戻す。
    func express(_ mood: Mood, for duration: Duration) {
        residentMood = mood
        Task {
            try? await Task.sleep(for: duration)
            if residentMood == mood { residentMood = thinking > 0 ? .think : restingMood }
        }
    }

    var halo: Halo {
        if flash { return .flash }
        if thinking > 0 { return .thinking }
        if micLive { return .mic }
        return .none
    }

    var hasItems: Bool { itemCount + tabs.count > 0 }

    /// 右の数字を 1 回弾ませる
    func bumpCount() {
        countBump = true
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            countBump = false
        }
    }

    /// 一度だけ呑み込む。きゅっと縮んで、ぷくっと膨らんで、揺れて戻る。
    func gulp() {
        residentMood = .munch
        withAnimation(.spring(duration: 0.12, bounce: 0.1)) { gulpScale = CGSize(width: 0.90, height: 0.84) }
        Task {
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.spring(duration: 0.22, bounce: 0.55)) { gulpScale = CGSize(width: 1.08, height: 1.12) }
            try? await Task.sleep(for: .milliseconds(170))
            withAnimation(.spring(duration: 0.4, bounce: 0.45)) { gulpScale = CGSize(width: 1, height: 1) }
            try? await Task.sleep(for: .milliseconds(560))
            residentMood = thinking > 0 ? .think : restingMood
        }
    }

    /// 白く一瞬だけ満ちる。
    func flashHalo() {
        withAnimation(.easeOut(duration: 0.12)) { flash = true }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.easeIn(duration: 0.3)) { flash = false }
        }
    }
}
