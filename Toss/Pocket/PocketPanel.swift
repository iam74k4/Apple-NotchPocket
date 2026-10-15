import AppKit
import SwiftUI

/// ポケットのカード。ノッチの下 6pt に落ちてくる。閉じるときは上に吸い込まれる。
final class PocketPanel: NSPanel {
    var onClose: (() -> Void)?
    private(set) var isShown = false
    private var hosting: NSView?

    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // 画面共有と収録に映さない。開発中に確認で撮りたいときだけ、環境変数 TOSS_SHARE=1 で映す。
        sharingType = ProcessInfo.processInfo.environment["TOSS_SHARE"] == "1" ? .readOnly : .none
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        alphaValue = 0
    }

    override var canBecomeKey: Bool { true }

    func host<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        contentView = hosting
        self.hosting = hosting
    }

    func show() {
        isShown = true
        let final = frame
        setFrame(final.offsetBy(dx: 0, dy: 10), display: false)
        orderFrontRegardless()
        makeKey()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.3
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
            animator().setFrame(final, display: true)
        }
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        let final = frame
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
            animator().setFrame(final.offsetBy(dx: 0, dy: 10), display: true)
        }, completionHandler: {
            MainActor.assumeIsolated {
                self.orderOut(nil)
                self.setFrame(final, display: false)
            }
        })
    }

    override func cancelOperation(_ sender: Any?) {
        onClose?()
    }

    override func resignKey() {
        super.resignKey()
        if isShown { onClose?() }
    }
}
