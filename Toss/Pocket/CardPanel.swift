import AppKit
import SwiftUI

/// ノッチの下に落ちてくるカード（ポケットと初回の案内）。閉じるときは上に吸い込まれる。
final class CardPanel: NSPanel {
    var onClose: (() -> Void)?
    /// 文字の欄の外でのキー（↑↓ Enter ⌫ Tab Esc ⌘Z ⌘,）。処理したら true。
    /// 中身の部品（スクロールなど）に取られないよう、配る前に見る。
    var onKey: ((NSEvent) -> Bool)?
    /// 文字の欄の中でのキー（Esc だけ）。処理したら true。
    var onFieldKey: ((NSEvent) -> Bool)?
    /// Esc。true を返したら閉じない（答えを消しただけ）。
    var onEscape: (() -> Bool)?
    /// メニュー（… や右クリック）を開いている間は、外のクリックで閉じない
    private var menuTracking = false
    /// メニューを開いたときにキーだったか。閉じたら、そのときだけキーを取り戻す（ほかのメニューで初回の案内がキーを奪わない）
    private var wasKeyAtMenuBegin = false
    /// 中身が自分で登場の動きをするなら true（パネルはすぐ出し、alpha は動かさない）
    var contentAnimates = false
    var onVisibilityChange: ((Bool) -> Void)?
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
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.menuTracking = true
                self.wasKeyAtMenuBegin = self.isKeyWindow
            }
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.menuTracking = false
                // 自分から開いたメニューを閉じたら、キーを取り戻す（外をクリックしたら閉じる、を保つ）
                guard self.wasKeyAtMenuBegin else { return }
                self.wasKeyAtMenuBegin = false
                DispatchQueue.main.async { if self.isShown, !self.isKeyWindow { self.makeKey() } }
            }
        }
    }

    override var canBecomeKey: Bool { true }

    func host<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        contentView = hosting
        self.hosting = hosting
    }

    func show() {
        isShown = true
        if contentAnimates {
            alphaValue = 1
            orderFrontRegardless()
            makeKey()
            onVisibilityChange?(true)
            return
        }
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
        if contentAnimates {
            onVisibilityChange?(false)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, !self.isShown else { return }
                self.orderOut(nil)
            }
            return
        }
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

    /// 文字の欄（フィールドエディタ）を打っている最中か
    var isEditingText: Bool { firstResponder is NSText }

    /// ⌘ の付いたキー（⌘Z、⌘,、⌘⌫）は、メインメニューより先にここへ来る。
    /// 欄で文字を打ったあとはメニューの「取り消す」が文字の取り消しを取ってしまうので、先に行の操作に回す
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if isShown, !isEditingText, event.type == .keyDown, onKey?(event) == true { return true }
        return super.performKeyEquivalent(with: event)
    }

    /// 全キーボード操作で、ボタンなどにフォーカスがあるか（パネルや中身の土台ではない物が最初の応答者）
    var controlHasFocus: Bool {
        guard NSApp.isFullKeyboardAccessEnabled, let responder = firstResponder else { return false }
        return responder !== self && responder !== contentView
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, isShown {
            let handled = isEditingText ? onFieldKey?(event) : onKey?(event)
            if handled == true { return }
        }
        super.sendEvent(event)
    }

    override func cancelOperation(_ sender: Any?) {
        if onEscape?() == true { return }
        onClose?()
    }

    override func resignKey() {
        super.resignKey()
        // メニューを開くとパネルはキーを手放すことがあるが、閉じない。
        // 知らせの順が前後してもよいように、一拍おいてから見る
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isShown, !self.menuTracking, !self.isKeyWindow else { return }
            self.onClose?()
        }
    }
}
