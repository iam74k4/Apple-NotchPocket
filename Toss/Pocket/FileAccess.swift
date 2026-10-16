import Foundation
import OSLog
import TossCore

/// 投げたファイルへの道。場所の文字列ではなくブックマークで覚えるので、動かしても名前を変えても追える。
/// サンドボックス（App Store 版）では、ドロップで得た許可をブックマークに封じ、使う直前に開く。
@MainActor
enum FileAccess {
    static let log = Logger(subsystem: "com.iam74k4.NotchPocket", category: "files")
    static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

    private static var creationOptions: URL.BookmarkCreationOptions { isSandboxed ? [.withSecurityScope] : [] }
    private static var resolutionOptions: URL.BookmarkResolutionOptions { isSandboxed ? [.withSecurityScope, .withoutUI] : [.withoutUI] }
    /// 許可を開いたままの URL（サンドボックスだけ）。ポケットの項目の数までしか増えない。
    private static var opened: [UUID: URL] = [:]

    static func bookmark(for url: URL) -> Data? {
        do {
            return try url.bookmarkData(options: creationOptions, includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            log.error("bookmark failed for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// ファイルの項目を、使う直前に整える。今の場所を返し、サンドボックスなら許可を開く。
    /// 動いていたら path と bookmark を新しくした項目を返す（呼ぶ側が保存する）。見つからない、ゴミ箱にあるなら nil。
    /// 文や URL の項目はそのまま返す。
    static func prepare(_ item: Item) -> Item? {
        guard item.kind == .file || item.kind == .image, let path = item.path else { return item }
        var updated = item
        if let data = item.bookmark {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: resolutionOptions, relativeTo: nil, bookmarkDataIsStale: &stale) else {
                log.info("bookmark did not resolve: \(item.title, privacy: .public)")
                return FileManager.default.fileExists(atPath: path) && !isSandboxed ? item : nil
            }
            if url.path.contains("/.Trash/") { return nil }
            if isSandboxed, opened[item.id]?.path != url.path {
                // 動いた物は、新しい場所で許可を開き直す
                opened.removeValue(forKey: item.id)?.stopAccessingSecurityScopedResource()
                if url.startAccessingSecurityScopedResource() { opened[item.id] = url }
            }
            if stale || url.path != path {
                let oldName = (path as NSString).lastPathComponent
                updated.path = url.path
                if updated.title == oldName { updated.title = url.lastPathComponent }
                if let fresh = bookmark(for: url) { updated.bookmark = fresh }
            }
            return updated
        }
        // ブックマークを持たない古い項目。まだそこにあれば、ここで覚え直す
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        updated.bookmark = bookmark(for: URL(fileURLWithPath: path))
        return updated
    }

    /// 項目を消したら、開いていた許可を閉じる。
    static func release(_ id: UUID) {
        opened.removeValue(forKey: id)?.stopAccessingSecurityScopedResource()
    }

    static var downloads: URL { FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0] }

    /// 書き出す。まず元のファイルの隣に、書けなければダウンロードに。同じ名前があれば「名前 2」にして上書きしない。
    /// 書けた場所と、ダウンロードに逃げたかを返す。
    static func write(near source: URL, name: String, ext: String, _ body: (URL) -> Bool) -> (url: URL, inDownloads: Bool)? {
        let beside = unique(source.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension(ext))
        if body(beside), FileManager.default.fileExists(atPath: beside.path) { return (beside, false) }
        try? FileManager.default.removeItem(at: beside)   // 書きかけを残さない（unique で選んだ、元は無かった名前）
        log.info("could not write beside \(source.lastPathComponent, privacy: .public); falling back to Downloads")
        let fallback = unique(downloads.appendingPathComponent(name).appendingPathExtension(ext))
        if body(fallback), FileManager.default.fileExists(atPath: fallback.path) { return (fallback, true) }
        try? FileManager.default.removeItem(at: fallback)
        return nil
    }

    static func unique(_ url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else { return url }
        let dir = url.deletingLastPathComponent(), stem = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        for n in 2...999 {
            let candidate = dir.appendingPathComponent("\(stem) \(n)").appendingPathExtension(ext)
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return url
    }

    /// 書き出した物をポケットの項目にする。
    static func producedItem(at url: URL) -> Item {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
        var item = Item.file(path: url.path, byteCount: size)
        item.bookmark = bookmark(for: url)
        return item
    }
}
