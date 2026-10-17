import AppKit
import TossCore

/// 投げながら選ぶ。ドラッグ中にノッチの上で 0.4 秒止まると、行き先の扇が下に開く。そのまま滑らせて離すと、その行き先へ直行する。
@MainActor
final class FanPanel: NSPanel {
    private var tiles: [FanTileView] = []
    private(set) var isShown = false

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        sharingType = ProcessInfo.processInfo.environment["TOSS_SHARE"] == "1" ? .readOnly : .none
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { false }

    func show(destinations: [Destination], below notch: CGRect, onDrop: @escaping (Destination, [DropCatcherView.Dropped]) -> Void) {
        let tileSize = NSSize(width: 96, height: 66), gap: CGFloat = 6, pad: CGFloat = 8
        let width = CGFloat(destinations.count) * tileSize.width + CGFloat(destinations.count - 1) * gap + pad * 2
        let height = tileSize.height + pad * 2
        let frame = NSRect(x: notch.midX - width / 2, y: notch.minY - 6 - height, width: width, height: height)
        setFrame(frame, display: false)
        let root = NSView(frame: NSRect(origin: .zero, size: frame.size))
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white: 0.06, alpha: 0.9).cgColor
        root.layer?.cornerRadius = 16
        root.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        root.layer?.borderWidth = 1
        tiles = []
        for (i, d) in destinations.enumerated() {
            let tile = FanTileView(frame: NSRect(x: pad + CGFloat(i) * (tileSize.width + gap), y: pad, width: tileSize.width, height: tileSize.height), destination: d)
            tile.onDrop = { dropped in onDrop(d, dropped) }
            root.addSubview(tile)
            tiles.append(tile)
        }
        contentView = root
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            animator().alphaValue = 1
        }
        isShown = true
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.14
            animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated { if !self.isShown { self.orderOut(nil) } }
        })
    }
}

/// 扇の 1 枚。アイコンと名前。乗ると明るくなる。ドロップでその行き先へ。
final class FanTileView: NSView {
    let destination: Destination
    var onDrop: (([DropCatcherView.Dropped]) -> Void)?
    private var highlighted = false { didSet { needsDisplay = true } }
    private let label = NSTextField(labelWithString: "")
    private let icon = NSImageView()

    static let symbols: [String: String] = [
        "copy": "doc.on.doc", "open": "arrow.up.forward.app", "airdrop": "airplane.circle", "jpeg": "photo", "resize": "arrow.down.right.and.arrow.up.left", "zip": "archivebox",
        "translate": "character.bubble", "reveal": "folder", "pin": "pin", "copyText": "text.viewfinder", "reminder": "checklist", "calendar": "calendar",
    ]

    init(frame: NSRect, destination: Destination) {
        self.destination = destination
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL, .URL, .string] + PromisedFiles.draggedTypes)
        wantsLayer = true
        icon.image = NSImage(systemSymbolName: Self.symbols[destination.id] ?? "tray", accessibilityDescription: Wording.local(destination.name))
        icon.symbolConfiguration = .init(pointSize: 20, weight: .medium)
        icon.contentTintColor = .white
        icon.frame = NSRect(x: 0, y: 30, width: frame.width, height: 26)
        icon.imageAlignment = .alignCenter
        addSubview(icon)
        label.stringValue = Wording.local(destination.name)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 4, y: 8, width: frame.width - 8, height: 16)
        addSubview(label)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        (highlighted ? NSColor(red: 0.30, green: 0.78, blue: 0.83, alpha: 0.35) : NSColor.white.withAlphaComponent(0.08)).setFill()
        path.fill()
        if highlighted {
            NSColor(red: 0.30, green: 0.78, blue: 0.83, alpha: 0.9).setStroke()
            path.lineWidth = 1.5
            path.stroke()
        }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        highlighted = true
        Feedback.hover()
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        highlighted = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        highlighted = false
        let receivers = PromisedFiles.receivers(in: sender.draggingPasteboard)
        if !receivers.isEmpty {
            let onDrop = self.onDrop
            PromisedFiles.receive(receivers) { urls in
                guard !urls.isEmpty else { return }
                onDrop?(urls.map { .fileURL($0) })
            }
            return true
        }
        let dropped = DropCatcherView.parse(sender.draggingPasteboard)
        guard !dropped.isEmpty else { return false }
        onDrop?(dropped)
        return true
    }
}
