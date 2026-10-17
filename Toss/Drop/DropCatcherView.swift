import AppKit
import SwiftUI
import TossCore

/// 受け取り口。ファイル、テキスト、URL、ファイルプロミス（写真 App、Safari の画像、Mail）のドロップを受け、クリックを伝える。ホバーでは何も起きない。
final class DropCatcherView: NSView {
    enum Dropped {
        case text(String)
        case url(URL)
        case fileURL(URL)
    }

    var onEnter: (() -> Void)?
    var onExit: (() -> Void)?
    var onDrop: (([Dropped]) -> Void)?
    var onClick: (() -> Void)?
    var onPress: ((Bool) -> Void)?
    /// 実機のノッチの高さ。ドラッグ像を吸い込む先（ノッチの中心）を決めるのに使う。
    var hardwareHeight: CGFloat = 32
    /// 口の範囲（ビュー座標）。パネルは余白の分だけ広いので、黒い形の近くだけを受け取る。
    var mouthRect: () -> CGRect = { .zero }
    private var inMouth = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL, .string] + PromisedFiles.draggedTypes)
    }

    required init?(coder: NSCoder) { nil }

    func host<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // 画面読み上げ: ノッチは 1 つのボタン。押すとポケットが開く
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? { "NotchPocket" }
    override func accessibilityHelp() -> String? { String(localized: "ファイルや文をここへドロップすると、ポケットに入ります。押すとポケットを開きます") }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func mouseDown(with event: NSEvent) {
        onPress?(true)
    }

    override func mouseUp(with event: NSEvent) {
        onPress?(false)
        if event.clickCount == 1, bounds.contains(convert(event.locationInWindow, from: nil)) { onClick?() }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        // ドロップしたとき、ドラッグ像をノッチの中心へ吸い込む（updateDraggingItemsForDrag で行き先を決める）
        sender.animatesToDestination = true
        return track(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        track(sender)
    }

    /// 口の中に入った瞬間に onEnter、出た瞬間に onExit。口の外では受け取らない。
    private func track(_ sender: NSDraggingInfo) -> NSDragOperation {
        let point = convert(sender.draggingLocation, from: nil)
        let inside = mouthRect().contains(point)
        if inside != inMouth {
            inMouth = inside
            if inside { onEnter?() } else { onExit?() }
        }
        return inside ? .copy : []
    }

    override func updateDraggingItemsForDrag(_ sender: NSDraggingInfo?) {
        guard let sender else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.maxY - hardwareHeight / 2)
        let target = CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)
        sender.enumerateDraggingItems(options: [], for: self, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, _, _ in
            item.draggingFrame = target
        }
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if inMouth { inMouth = false; onExit?() }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        inMouth = false
        // 写真 App や Safari の画像は、ドロップのあとでファイルが書き出される。届いたら投げる
        let receivers = PromisedFiles.receivers(in: sender.draggingPasteboard)
        if !receivers.isEmpty {
            // 届くのが遅いことがある。ビューではなく、受け取る閉包を持っておく
            let onDrop = self.onDrop
            PromisedFiles.receive(receivers) { urls in
                guard !urls.isEmpty else { return }
                onDrop?(urls.map { .fileURL($0) })
            }
            return true
        }
        let dropped = Self.parse(sender.draggingPasteboard)
        guard !dropped.isEmpty else { return false }
        onDrop?(dropped)
        return true
    }

    /// ペーストボードから、受け取る物を読む。ファイル、URL、文字の順。
    /// 文だけの受け取り（ショートカット）。URL だけならリンク。
    static func parse(text: String) -> [Dropped] {
        if let url = Item.urlInText(text) { return [.url(url)] }
        return [.text(text)]
    }

    static func parse(_ pb: NSPasteboard) -> [Dropped] {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return urls.map { .fileURL($0) }
        }
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], let first = urls.first, !first.isFileURL {
            return [.url(first)]
        }
        if let string = pb.string(forType: .string) {
            if let url = Item.urlInText(string) { return [.url(url)] }
            return [.text(string)]
        }
        return []
    }

    /// ドラッグ中のペーストボードから、種類だけ先に見る（扇の行き先を決めるため）。
    static func kindOfDrag() -> ItemKind? {
        let pb = NSPasteboard(name: .drag)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], let first = urls.first {
            return Item.imageExtensions.contains(first.pathExtension.lowercased()) ? .image : .file
        }
        // ファイルプロミス（写真、Safari の画像、メール）は、受け取る物の型で決める
        let receivers = PromisedFiles.receivers(in: pb)
        if !receivers.isEmpty {
            if receivers.allSatisfy({ PromisedFiles.isEmail($0.fileTypes) }) { return .text }
            return receivers.contains { PromisedFiles.isImage($0.fileTypes) } ? .image : .file
        }
        if (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL])?.first != nil { return .url }
        if pb.string(forType: .string) != nil { return .text }
        return nil
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        inMouth = false
        onExit?()
    }
}
