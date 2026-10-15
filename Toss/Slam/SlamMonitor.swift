import AppKit
import TossCore

/// ボタンを押していない移動だけを見て、叩いたらポケットを開く。カーソルの位置は住人の目にも渡す。
/// ドラッグ＆ドロップが始まったかも見る（ドラッグ用ペーストボードの changeCount が変わる）。権限は要らない。
@MainActor
final class SlamMonitor {
    var target: SlamDetector.Target
    var detector = SlamDetector()
    var enabled = true
    /// 叩いた速さ（pt/ms）付き
    var onSlam: (Double) -> Void
    var onMove: ((NSPoint) -> Void)?
    /// ドラッグ＆ドロップの開始（true）と終了（false）
    var onDragSession: ((Bool) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var dragMonitors: [Any] = []
    private var dragBaseline = 0
    private var inDragSession = false
    private var lastDragEvent: TimeInterval = 0
    private var dragWatchdog: Timer?
    private var previous: SlamDetector.Sample?
    private var lastSlam: TimeInterval = 0

    init(target: SlamDetector.Target, onSlam: @escaping (Double) -> Void) {
        self.target = target
        self.onSlam = onSlam
    }

    func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { event in
            MainActor.assumeIsolated { self.handle(event) }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { event in
            MainActor.assumeIsolated { self.handle(event) }
            return event
        }
        let dragMask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        dragBaseline = NSPasteboard(name: .drag).changeCount
        if let m = NSEvent.addGlobalMonitorForEvents(matching: dragMask, handler: { event in
            MainActor.assumeIsolated { self.handleDrag(event) }
        }) { dragMonitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: dragMask, handler: { event in
            MainActor.assumeIsolated { self.handleDrag(event) }
            return event
        }) { dragMonitors.append(m) }
    }

    /// 何かをつまんで動かし始めると、ドラッグ用ペーストボードの changeCount が変わる。
    /// ウインドウの移動や文字の選択では変わらないので、それらでは光らない。
    private func handleDrag(_ event: NSEvent) {
        let pasteboard = NSPasteboard(name: .drag)
        switch event.type {
        case .leftMouseDown:
            dragBaseline = pasteboard.changeCount
        case .leftMouseDragged:
            lastDragEvent = event.timestamp
            if !inDragSession, pasteboard.changeCount != dragBaseline {
                inDragSession = true
                onDragSession?(true)
                // ドロップで leftMouseUp が届かないことがあるので、動きが止まったら終わりにする
                dragWatchdog?.invalidate()
                dragWatchdog = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkDragEnded() }
                }
            }
        case .leftMouseUp:
            endDragSession()
        default:
            break
        }
    }

    private func checkDragEnded() {
        guard inDragSession else { dragWatchdog?.invalidate(); return }
        if ProcessInfo.processInfo.systemUptime - lastDragEvent > 1.5 { endDragSession() }
    }

    func endDragSession() {
        dragWatchdog?.invalidate()
        dragWatchdog = nil
        guard inDragSession else { return }
        inDragSession = false
        onDragSession?(false)
    }

    private func handle(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        onMove?(point)
        let sample = SlamDetector.Sample(x: point.x, y: point.y, time: event.timestamp)
        defer { previous = sample }
        guard enabled, let previous else { return }
        guard detector.isSlam(from: previous, to: sample, target: target) else { return }
        guard event.timestamp - lastSlam > detector.cooldown else { return }
        lastSlam = event.timestamp
        let velocity = (sample.y - previous.y) / ((sample.time - previous.time) * 1000)
        onSlam(velocity)
    }
}
