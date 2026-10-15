import AppKit
import SwiftUI

/// 受け取り口。ファイル、テキスト、URL のドロップを受け、クリックを伝える。ホバーでは何も起きない。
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
        registerForDraggedTypes([.fileURL, .URL, .string])
    }

    required init?(coder: NSCoder) { nil }

    func host<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        hosting.frame = bounds
        hosting.autoresizingMask = [.width, .height]
        addSubview(hosting)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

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
        let pb = sender.draggingPasteboard
        var dropped: [Dropped] = []
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            dropped = urls.map { .fileURL($0) }
        } else if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL], let first = urls.first, !first.isFileURL {
            dropped = [.url(first)]
        } else if let string = pb.string(forType: .string) {
            dropped = [.text(string)]
        }
        guard !dropped.isEmpty else { return false }
        onDrop?(dropped)
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        inMouth = false
        onExit?()
    }
}
