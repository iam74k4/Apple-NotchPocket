import Carbon
import AppKit

/// Carbon のホットキー。権限が要らない。1 つの id に 1 つの処理。
@MainActor
final class HotKey {
    nonisolated static let space = UInt32(kVK_Space)
    nonisolated static let v = UInt32(kVK_ANSI_V)
    nonisolated static let t = UInt32(kVK_ANSI_T)
    nonisolated static let controlOption = UInt32(controlKey | optionKey)
    nonisolated static let controlOptionShift = UInt32(controlKey | optionKey | shiftKey)

    /// NSEvent の修飾キーを Carbon の値に。
    static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    /// 「⌃ ⌥ Space」のような表示。
    static func label(code: UInt32, modifiers: UInt32, event: NSEvent? = nil) -> String {
        var parts: [String] = []
        if modifiers & UInt32(controlKey) != 0 { parts.append("⌃") }
        if modifiers & UInt32(optionKey) != 0 { parts.append("⌥") }
        if modifiers & UInt32(shiftKey) != 0 { parts.append("⇧") }
        if modifiers & UInt32(cmdKey) != 0 { parts.append("⌘") }
        let names: [UInt32: String] = [49: "Space", 36: "↩", 48: "Tab", 51: "⌫", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑",
                                       122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8"]
        let key = names[code] ?? (event?.charactersIgnoringModifiers?.uppercased() ?? "?")
        parts.append(key)
        return parts.joined(separator: " ")
    }

    private static var handlers: [UInt32: () -> Void] = [:]
    private static var installed = false
    nonisolated(unsafe) private var ref: EventHotKeyRef?
    private let id: UInt32

    init(keyCode: UInt32, modifiers: UInt32, id: UInt32 = 1, handler: @escaping () -> Void) {
        self.id = id
        HotKey.handlers[id] = handler
        HotKey.installHandlerIfNeeded()
        let hotKeyID = EventHotKeyID(signature: OSType(0x544F5353), id: id) // "TOSS"
        RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
    }

    private static func installHandlerIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
            MainActor.assumeIsolated {
                HotKey.handlers[hotKeyID.id]?()
            }
            return noErr
        }, 1, &spec, nil, nil)
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
    }
}
