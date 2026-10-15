import Carbon
import AppKit

/// Carbon のホットキー。権限が要らない。1 つの id に 1 つの処理。
@MainActor
final class HotKey {
    static let space = UInt32(kVK_Space)
    static let v = UInt32(kVK_ANSI_V)
    static let controlOption = UInt32(controlKey | optionKey)
    static let controlOptionShift = UInt32(controlKey | optionKey | shiftKey)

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
