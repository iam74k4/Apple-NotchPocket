import AppKit
import OSLog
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
    /// 口の範囲（Cocoa 座標）。ウインドウの投げ込みの判定に使う。
    var mouthRect: NSRect = .zero
    /// ウインドウを動かしている（moving）、口に乗っている（over）
    var onWindowDragging: ((Bool, Bool) -> Void)?
    /// ウインドウを口の中で離した
    var onWindowThrow: ((CGWindowID) -> Void)?
    /// 二本指で下へ引いた（true）、上へ払った（false）。ノッチの上か、ポケットの上で。
    var onSwipe: ((Bool) -> Void)?
    /// ポケットの枠（Cocoa 座標）。上へ払って閉じる判定に使う。
    var pocketRect: NSRect = .zero
    var swipeEnabled = true
    /// 較正中は、閾値に関係なく上向きに横切った速さを渡す
    var onCalibrationSample: ((Double) -> Void)?
    private var swipeMonitors: [Any] = []
    private var swipeTotal: CGFloat = 0
    private var swipeFired = false
    private var candidate: (id: CGWindowID, bounds: CGRect)?
    private var candidateMoved = false
    private var lastBoundsCheck: TimeInterval = 0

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

    private static let log = Logger(subsystem: "com.iam74k4.NotchPocket", category: "monitor")
    /// 画面全体のマウスの動きが届いているか（サンドボックスでの確認用に、最初の 1 回だけ記録する）
    private var sawGlobalMove = false

    func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { event in
            MainActor.assumeIsolated {
                if !self.sawGlobalMove { self.sawGlobalMove = true; Self.log.notice("global mouseMoved arriving") }
                self.handle(event)
            }
        }
        Self.log.notice("monitors installed global=\(self.globalMonitor != nil, privacy: .public) dragChangeCount=\(NSPasteboard(name: .drag).changeCount, privacy: .public)")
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
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: { event in
            MainActor.assumeIsolated { self.handleSwipe(event) }
        }) { swipeMonitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { event in
            MainActor.assumeIsolated { self.handleSwipe(event) }
            return event
        }) { swipeMonitors.append(m) }
    }

    /// トラックパッドの二本指。ノッチの上で 24pt 下へ引くと開く。ノッチかポケットの上で 24pt 上へ払うと閉じる。
    /// 1 回のジェスチャで 1 回だけ。マウスのホイールは数えない。
    private func handleSwipe(_ event: NSEvent) {
        guard swipeEnabled, event.hasPreciseScrollingDeltas else { return }
        let location = NSEvent.mouseLocation
        let overNotch = mouthRect.contains(location)
        let overPocket = pocketRect.contains(location)
        guard overNotch || overPocket else { swipeTotal = 0; return }
        switch event.phase {
        case .began:
            swipeTotal = 0
            swipeFired = false
        case .changed:
            guard !swipeFired else { return }
            // 指の向きで数える。ナチュラルなスクロールでは指を下へ動かすと scrollingDeltaY が正、切っていると負になる
            swipeTotal += event.isDirectionInvertedFromDevice ? event.scrollingDeltaY : -event.scrollingDeltaY
            if swipeTotal > 24, overNotch {
                swipeFired = true
                onSwipe?(true)
            } else if swipeTotal < -24 {
                swipeFired = true
                onSwipe?(false)
            }
        case .ended, .cancelled:
            swipeTotal = 0
            swipeFired = false
        default:
            break
        }
    }

    /// 何かをつまんで動かし始めると、ドラッグ用ペーストボードの changeCount が変わる。
    /// ウインドウの移動や文字の選択では変わらないので、それらでは光らない。
    private func handleDrag(_ event: NSEvent) {
        let pasteboard = NSPasteboard(name: .drag)
        switch event.type {
        case .leftMouseDown:
            dragBaseline = pasteboard.changeCount
            candidate = WindowStash.window(at: WindowStash.cgPoint(NSEvent.mouseLocation)).map { ($0.id, $0.bounds) }
            candidateMoved = false
        case .leftMouseDragged:
            lastDragEvent = event.timestamp
            trackWindowDrag(event)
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
            if candidateMoved, !inDragSession, let candidate, mouthRect.contains(NSEvent.mouseLocation) {
                onWindowThrow?(candidate.id)
            }
            if candidateMoved { onWindowDragging?(false, false) }
            candidate = nil
            candidateMoved = false
            endDragSession()
        default:
            break
        }
    }

    /// 押したときに下にあったウインドウが 20pt 以上動いたら「ウインドウを動かしている」。50ms に 1 回だけ見る。
    private func trackWindowDrag(_ event: NSEvent) {
        guard let candidate, !inDragSession else { return }
        if !candidateMoved {
            guard event.timestamp - lastBoundsCheck > 0.05 else { return }
            lastBoundsCheck = event.timestamp
            guard let now = WindowStash.currentBounds(candidate.id) else { return }
            if hypot(now.minX - candidate.bounds.minX, now.minY - candidate.bounds.minY) > 20 {
                candidateMoved = true
            }
        }
        if candidateMoved {
            onWindowDragging?(true, mouthRect.contains(NSEvent.mouseLocation))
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
        guard let previous else { return }
        if let onCalibrationSample {
            var loose = detector
            loose.threshold = 0.25
            if loose.isSlam(from: previous, to: sample, target: target) {
                onCalibrationSample((sample.y - previous.y) / ((sample.time - previous.time) * 1000))
            }
            return
        }
        guard enabled else { return }
        guard detector.isSlam(from: previous, to: sample, target: target) else { return }
        guard event.timestamp - lastSlam > detector.cooldown else { return }
        lastSlam = event.timestamp
        let velocity = (sample.y - previous.y) / ((sample.time - previous.time) * 1000)
        onSlam(velocity)
    }
}
