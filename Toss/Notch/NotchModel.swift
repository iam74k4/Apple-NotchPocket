import SwiftUI

/// ノッチの描画の状態。文字は持たない。
@MainActor
@Observable
final class NotchModel {
    enum Halo { case none, flash, thinking, mic }
    enum Mood { case idle, munch, think }

    var hardwareWidth: CGFloat = 200
    var hardwareHeight: CGFloat = 32
    var hasNotch = true
    var wingWidth: CGFloat = NotchGeometry.wingWidth

    var textCount = 0
    var fileCount = 0
    var showGlyphs = true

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

    var residentVisible = false
    var residentMood: Mood = .idle
    var pupil: CGPoint = .zero

    var halo: Halo {
        if flash { return .flash }
        if thinking > 0 { return .thinking }
        if micLive { return .mic }
        return .none
    }

    var hasItems: Bool { textCount + fileCount > 0 }

    /// 一度だけ呑み込む。縮んで、膨らんで、戻る。
    func gulp() {
        residentMood = .munch
        withAnimation(.spring(duration: 0.18, bounce: 0.2)) { gulpScale = CGSize(width: 0.94, height: 0.9) }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            withAnimation(.spring(duration: 0.2, bounce: 0.4)) { gulpScale = CGSize(width: 1.03, height: 1.06) }
            try? await Task.sleep(for: .milliseconds(200))
            withAnimation(.spring(duration: 0.18, bounce: 0.2)) { gulpScale = CGSize(width: 1, height: 1) }
            try? await Task.sleep(for: .milliseconds(400))
            residentMood = thinking > 0 ? .think : .idle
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
