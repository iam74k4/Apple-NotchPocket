import AppKit

/// 常に最前面、全スペース、フルスクリーンの上にも出る。フォーカスは奪わない。画面共有には映らない。
final class NotchPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        // 画面共有と収録に映さない。開発中に確認で撮りたいときだけ、環境変数 TOSS_SHARE=1 で映す。
        sharingType = ProcessInfo.processInfo.environment["TOSS_SHARE"] == "1" ? .readOnly : .none
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
