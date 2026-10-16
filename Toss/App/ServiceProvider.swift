import AppKit

/// サービスメニュー「Toss に投げる」の受け口。Info.plist の NSServices（project.yml）が NSMessage で指す。
/// 選んだ文、Finder のファイル、リンクを、ドロップと同じ道でポケットに入れる。
@MainActor
final class ServiceProvider: NSObject {
    private unowned let coordinator: Coordinator

    init(coordinator: Coordinator) {
        self.coordinator = coordinator
    }

    @objc func tossToNotch(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        let dropped = DropCatcherView.parse(pboard)
        guard !dropped.isEmpty else {
            error.pointee = String(localized: "投げられる物がありません") as NSString
            return
        }
        coordinator.receive(dropped)
    }
}
