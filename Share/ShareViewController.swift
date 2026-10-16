import AppKit

/// 共有メニューの「NotchPocket」。受け取った文とリンクを notchpocket://add で本体に渡し、すぐ閉じる。
/// 本体はノッチで呑み込んで読む（ポケットは開かない）。ファイルはノッチかサービスから（共有の拡張からは、
/// サンドボックスの本体にファイルの許可を渡せない）。
final class ShareViewController: NSViewController {
    /// URL に載せる文の上限。長いメールの本文でも、読むのは先頭なので足りる
    static let textLimit = 20_000

    override var nibName: NSNib.Name? { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1, height: 1))
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let fallback = items.compactMap { $0.attributedContentText?.string }.filter { !$0.isEmpty }
        let providers = items.flatMap { $0.attachments ?? [] }
        Task { @MainActor in
            var texts: [String] = []
            var links: [URL] = []
            for provider in providers {
                if provider.canLoadObject(ofClass: NSURL.self), let url = await Self.loadURL(provider), !url.isFileURL {
                    links.append(url)
                } else if provider.canLoadObject(ofClass: NSString.self), let text = await Self.loadString(provider), !text.isEmpty {
                    texts.append(text)
                }
            }
            if texts.isEmpty, links.isEmpty { texts = fallback }
            if let url = Self.handOffURL(texts: texts, links: links) {
                NSWorkspace.shared.open(url)
            }
            extensionContext?.completeRequest(returningItems: nil)
        }
    }

    /// notchpocket://add?text=…&url=… 。何も無ければ nil
    static func handOffURL(texts: [String], links: [URL]) -> URL? {
        var components = URLComponents()
        components.scheme = "notchpocket"
        components.host = "add"
        let items = texts.map { URLQueryItem(name: "text", value: String($0.prefix(textLimit))) }
            + links.map { URLQueryItem(name: "url", value: $0.absoluteString) }
        guard !items.isEmpty else { return nil }
        components.queryItems = items
        return components.url
    }

    private static func loadString(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                continuation.resume(returning: (object as? NSString).map { String($0) })
            }
        }
    }

    private static func loadURL(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                continuation.resume(returning: (object as? NSURL).map { $0 as URL })
            }
        }
    }
}
