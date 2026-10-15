import AppKit
import TossCore

/// ボタンを押していない移動だけを見て、叩いたらポケットを開く。カーソルの位置は住人の目にも渡す。
@MainActor
final class SlamMonitor {
    var target: SlamDetector.Target
    var detector = SlamDetector()
    var enabled = true
    var onSlam: () -> Void
    var onMove: ((NSPoint) -> Void)?

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var previous: SlamDetector.Sample?
    private var lastSlam: TimeInterval = 0

    init(target: SlamDetector.Target, onSlam: @escaping () -> Void) {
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
        onSlam()
    }
}
