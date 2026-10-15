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

    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 1 { onClick?() }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        onEnter?()
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onExit?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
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
        onExit?()
    }
}
