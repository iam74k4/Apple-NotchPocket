import SwiftUI

/// メニューバー常駐。Dock には出ない（LSUIElement）。入口はノッチと、このメニュー。
@main
struct TossApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Toss", image: "MenuBarIcon") {
            Button("ポケットを開く") { delegate.togglePocket() }
            Button("コピーした物を投げる　⌃⌥T") { delegate.tossClipboard() }
            if case .licensed = LicenseManager.shared.state {} else {
                Text(LicenseManager.shared.label)
            }
            Divider()
            SettingsLink { Text("設定…") }
            Divider()
            Button("Toss を終了") { NSApp.terminate(nil) }
        }
        Settings {
            SettingsView()
        }
    }
}
