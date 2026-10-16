import SwiftUI
import TossCore

/// メニューバー常駐。Dock には出ない（LSUIElement）。入口はノッチと、このメニュー。
@main
struct TossApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("NotchPocket", image: "MenuBarIcon") {
            // やることの数だけ。ノッチが見えない画面で使っているときの入口で、押すとポケットが先頭のやることを選んで開く。
            // 見出しや下書きは出さない。メニューは画面共有と収録に映る（ポケットとノッチは映らない）
            let model = PocketModel.shared
            let todos = model.actions
            if let first = todos.first {
                let overdue = todos.filter { $0.isOverdue(now: model.clock) }.count
                Button(overdue > 0 ? String(localized: "やること \(todos.count) 件（期限切れ \(overdue)）") : String(localized: "やること \(todos.count) 件")) {
                    delegate.showPocket(selecting: first.id)
                }
                Divider()
            }
            Button("ポケットを開く") { delegate.togglePocket() }
            Button("コピーした物を投げる　⌃⌥T") { delegate.tossClipboard() }
            if case .licensed = LicenseManager.shared.state {} else {
                Text(LicenseManager.shared.label)
            }
            Divider()
            SettingsLink { Text("設定…") }
            Divider()
            Button("NotchPocket を終了") { NSApp.terminate(nil) }
        }
        Settings {
            SettingsView()
        }
    }
}
