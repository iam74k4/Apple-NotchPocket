import AppKit
import Carbon
import SwiftUI

/// 「開くキー」を変える。押すと次のキーを待ち、修飾キー付きなら記録する。
struct HotKeyRecorderView: View {
    @AppStorage(SettingsKey.hotKeyLabel) private var label: String = "⌃ ⌥ Space"
    @State private var recording = false
    @State private var monitor: Any?
    @State private var note: String?

    var body: some View {
        HStack(spacing: 8) {
            Button(recording ? String(localized: "キーを押してください…") : label) { toggle() }
                .buttonStyle(.bordered)
                .monospaced()
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            if label != "⌃ ⌥ Space" {
                Button("既定に戻す") {
                    AppSettings.hotKeyCode = HotKey.space
                    AppSettings.hotKeyModifiers = HotKey.controlOption
                    AppSettings.hotKeyLabel = "⌃ ⌥ Space"
                }
                .buttonStyle(.borderless).font(.caption)
            }
        }
        .onDisappear { stop() }
    }

    private func toggle() {
        if recording { stop(); return }
        recording = true
        note = String(localized: "⌃ ⌥ ⌘ のどれかと一緒に")
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                handle(event)
            }
            return nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 { stop(); return }   // Esc で取り消し
        let mods = HotKey.carbonModifiers(event.modifierFlags)
        guard mods & UInt32(controlKey | optionKey | cmdKey) != 0 else { note = String(localized: "修飾キーが要ります"); return }
        AppSettings.hotKeyCode = UInt32(event.keyCode)
        AppSettings.hotKeyModifiers = mods
        AppSettings.hotKeyLabel = HotKey.label(code: UInt32(event.keyCode), modifiers: mods, event: event)
        note = nil
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}
