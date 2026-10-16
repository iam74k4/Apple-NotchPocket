import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: Coordinator?
    /// 起動の途中で届いた URL（共有メニューで、止まっているアプリが起こされたとき）。applicationDidFinishLaunching より先に来る
    private var pendingURLs: [URL] = []
    private var services: ServiceProvider?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // テストの実行中は本体を起動しない（本物のポケット、鍵束、ノッチに触らない）
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        let coordinator = Coordinator()
        self.coordinator = coordinator
        coordinator.start()
        // 右クリックの「サービス」→「Toss に投げる」。登録は Info.plist の NSServices。
        services = ServiceProvider(coordinator: coordinator)
        NSApp.servicesProvider = services
        NSUpdateDynamicServices()
        if !pendingURLs.isEmpty {
            coordinator.handle(pendingURLs)
            pendingURLs = []
        }
    }

    func togglePocket() {
        coordinator?.togglePocket()
    }

    func showPocket(selecting id: UUID) {
        coordinator?.showPocket(selecting: id)
    }

    func tossClipboard() {
        coordinator?.tossClipboard()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.restoreAllWindows()
    }

    /// toss:// で外から投げる。開発中の確認用で、1.2 の CLI の土台。
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let coordinator else { pendingURLs += urls; return }
        coordinator.handle(urls)
    }
}
