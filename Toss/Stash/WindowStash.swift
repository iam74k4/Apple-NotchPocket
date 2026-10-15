import AppKit
import ApplicationServices

/// ウインドウを仕舞う。本体は最小化し、翼にタブ、ポケットに行を出す。戻すと元の位置へ。
/// アクセシビリティの許可が要る（ここで初めて求める）。
@MainActor
final class WindowStash {
    struct Entry: Identifiable {
        let id: CGWindowID
        let pid: pid_t
        let appName: String
        let bundleID: String?
        let icon: NSImage?
        /// CG 座標（左上が原点）
        let frame: CGRect
        let title: String
        let ax: AXUIElement
    }

    enum Failure: Error { case notTrusted, windowNotFound, axFailed }

    private(set) var entries: [Entry] = []
    var onChange: (() -> Void)?

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// システムの許可ダイアログを出す。
    static func promptForTrust() {
        // kAXTrustedCheckOptionPrompt は並行性の検査に通らないので、同じ文字列をそのまま使う
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    @discardableResult
    func stash(windowNumber: CGWindowID) throws -> Entry {
        guard Self.isTrusted else { throw Failure.notTrusted }
        guard let info = Self.windowInfo(windowNumber), let pid = info[kCGWindowOwnerPID as String] as? pid_t else { throw Failure.windowNotFound }
        let bounds = Self.bounds(of: info)
        let app = AXUIElementCreateApplication(pid)
        guard let ax = Self.axWindow(app: app, matching: bounds) else { throw Failure.axFailed }
        guard AXUIElementSetAttributeValue(ax, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success else { throw Failure.axFailed }
        let running = NSRunningApplication(processIdentifier: pid)
        let entry = Entry(id: windowNumber, pid: pid,
                          appName: running?.localizedName ?? (info[kCGWindowOwnerName as String] as? String ?? ""),
                          bundleID: running?.bundleIdentifier, icon: running?.icon, frame: bounds,
                          title: info[kCGWindowName as String] as? String ?? "", ax: ax)
        entries.removeAll { $0.id == windowNumber }
        entries.insert(entry, at: 0)
        onChange?()
        return entry
    }

    func restore(id: CGWindowID) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        AXUIElementSetAttributeValue(entry.ax, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(entry.ax, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: entry.pid)?.activate()
        entries.removeAll { $0.id == id }
        onChange?()
    }

    func restoreLast() {
        if let first = entries.first { restore(id: first.id) }
    }

    func restoreAll() {
        for e in entries { restore(id: e.id) }
    }

    /// 戻してから閉じる（閉じるボタンを押す）。
    func close(id: CGWindowID) {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        AXUIElementSetAttributeValue(entry.ax, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        var button: CFTypeRef?
        if AXUIElementCopyAttributeValue(entry.ax, kAXCloseButtonAttribute as CFString, &button) == .success, let button {
            AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        }
        entries.removeAll { $0.id == id }
        onChange?()
    }

    // MARK: ウインドウを探す（許可不要）

    static func windowInfo(_ id: CGWindowID) -> [String: Any]? {
        (CGWindowListCopyWindowInfo([.optionIncludingWindow], id) as? [[String: Any]])?.first
    }

    static func bounds(of info: [String: Any]) -> CGRect {
        guard let dict = info[kCGWindowBounds as String] as? NSDictionary, let rect = CGRect(dictionaryRepresentation: dict) else { return .zero }
        return rect
    }

    /// カーソルの下にある、自分以外の普通のウインドウ。前から順に見る。point は CG 座標。
    static func window(at point: CGPoint) -> (id: CGWindowID, bounds: CGRect, pid: pid_t)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let me = getpid()
        for info in list {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let id = info[kCGWindowNumber as String] as? CGWindowID else { continue }
            let b = bounds(of: info)
            if b.contains(point) { return (id, b, pid) }
        }
        return nil
    }

    static func currentBounds(_ id: CGWindowID) -> CGRect? {
        windowInfo(id).map(bounds(of:))
    }

    /// Cocoa 座標（左下が原点）を CG 座標（左上が原点）に。
    static func cgPoint(_ p: NSPoint) -> CGPoint {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return CGPoint(x: p.x, y: h - p.y)
    }

    static func cocoaRect(_ r: CGRect) -> NSRect {
        let h = NSScreen.screens.first?.frame.height ?? 0
        return NSRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    private static func axWindow(app: AXUIElement, matching bounds: CGRect) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let windows = value as? [AXUIElement] else { return nil }
        for w in windows {
            if let f = frame(of: w), abs(f.minX - bounds.minX) < 2, abs(f.minY - bounds.minY) < 2, abs(f.width - bounds.width) < 2 {
                return w
            }
        }
        return nil
    }

    private static func frame(of window: AXUIElement) -> CGRect? {
        var posValue: CFTypeRef?, sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let posValue, let sizeValue else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &point), AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
}

/// 投げたウインドウの影がノッチに吸い込まれる演出。本体の最小化は裏で起きる。
@MainActor
enum WindowGhost {
    static func play(from cgFrame: CGRect, into notchCenter: NSPoint) {
        let start = WindowStash.cocoaRect(cgFrame)
        let panel = NSPanel(contentRect: start, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        let view = NSView(frame: NSRect(origin: .zero, size: start.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        view.layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        view.layer?.borderWidth = 1.5
        view.layer?.cornerRadius = 11
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        panel.orderFrontRegardless()
        let end = NSRect(x: notchCenter.x - 4, y: notchCenter.y - 4, width: 8, height: 8)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.34
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.55, 0, 0.9, 0.5)
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        })
    }
}
