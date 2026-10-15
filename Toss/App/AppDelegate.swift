import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var coordinator: Coordinator?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let coordinator = Coordinator()
        self.coordinator = coordinator
        coordinator.start()
    }

    func togglePocket() {
        coordinator?.togglePocket()
    }
}
