import SwiftUI
import TossCore

/// メニューバー常駐。Dock には出ない（LSUIElement）。入口はノッチと、このメニュー。
@main
struct TossApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("NotchPocket", image: "MenuBarIcon") {
            // やることの先頭 3 つ。ノッチが見えない画面で使っているときの入口。押すとポケットがその行を選んで開く
            let todos = Array(PocketModel.shared.actions.prefix(3))
            if !todos.isEmpty {
                Section("やること") {
                    ForEach(todos) { action in
                        Button { delegate.showPocket(selecting: action.id) } label: {
                            Text(action.item.understanding?.title ?? action.item.title)
                            Text(PocketRow.joined(Wording.glance(Glance.line(for: action.item), item: action.item, overdue: action.isOverdue())))
                        }
                    }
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
