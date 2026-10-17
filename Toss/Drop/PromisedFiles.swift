import AppKit
import UniformTypeIdentifiers

/// ファイルプロミスで届くドラッグ（写真 App の写真、Safari の画像、Mail のメッセージ）。
/// 実際のファイルはドロップのあとで書き出される。投げるたびに受け取り用のフォルダを 1 つ作って、そこに受ける。
/// ノッチ（DropCatcherView）と扇（FanTileView）の両方で使う。
/// 受け取ったファイルはポケットが指している間は消さない。Received/ の片付けはまだしていない。
enum PromisedFiles {
    /// 受け取りを待つ時間。1 つ届くたびに延びる（iCloud の写真は書き出しに時間がかかる）。上限を過ぎたら届いた分だけで先へ進む
    static let idleTimeout: TimeInterval = 20
    static let maxWait: TimeInterval = 120
    /// 1 つも受け取れなかったとき（呼ぶ側が知らせを出す）
    @MainActor static var onFailure: (() -> Void)?
    /// 受け取り用のフォルダの親（Application Support/NotchPocket/Received）
    static var root: URL { AppPaths.support.appendingPathComponent("Received", isDirectory: true) }

    /// ドラッグとして受け付ける型（registerForDraggedTypes に足す）
    static var draggedTypes: [NSPasteboard.PasteboardType] {
        NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
    }

    /// 受け取るプロミス。実際のファイル URL があればそちらを使うので空。
    /// Safari のリンクのように、ウェブの URL も一緒に来ているときは、画像、PDF、メールのプロミスだけを受ける（リンクはリンクのまま）
    @MainActor
    static func receivers(in pb: NSPasteboard) -> [NSFilePromiseReceiver] {
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { return [] }
        let receivers = pb.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver] ?? []
        guard !receivers.isEmpty else { return [] }
        let hasWebURL = (pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL])?.contains { !$0.isFileURL } ?? false
        guard hasWebURL else { return receivers }
        return receivers.filter { isContent($0.fileTypes) }
    }

    /// 画像、PDF、メールの型か（ドラッグ中の扇の行き先にも使う）
    static func isContent(_ fileTypes: [String]) -> Bool {
        fileTypes.contains { id in
            guard let type = UTType(id) else { return false }
            return type.conforms(to: .image) || type.conforms(to: .pdf) || type.conforms(to: .emailMessage) || id == "com.apple.mail.email"
        }
    }

    static func isImage(_ fileTypes: [String]) -> Bool {
        fileTypes.contains { UTType($0)?.conforms(to: .image) == true }
    }

    /// メールのプロミス（Mail の一覧から引いたメッセージ）。受け取ると文の物になるので、扇は文の行き先を出す
    static func isEmail(_ fileTypes: [String]) -> Bool {
        fileTypes.contains { $0 == "com.apple.mail.email" || UTType($0)?.conforms(to: .emailMessage) == true || UTType($0)?.preferredFilenameExtension == "eml" }
    }

    /// 全部届いたら（または timeout で、届いた分だけ）、ファイルの URL をメインで返す。1 つも届かなければ空
    @MainActor
    static func receive(_ receivers: [NSFilePromiseReceiver], completion: @escaping @MainActor ([URL]) -> Void) {
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        // 1 つも届かなければ、空のフォルダを消して知らせる
        let finish: @MainActor ([URL]) -> Void = { urls in
            if urls.isEmpty {
                try? FileManager.default.removeItem(at: folder)
                onFailure?()
            }
            completion(urls)
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            finish([])
            return
        }
        let expected = receivers.reduce(0) { $0 + max(1, $1.fileTypes.count) }
        let collector = Collector(expected: expected, completion: finish)
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        for receiver in receivers {
            // 受け取りの列（別のスレッド）から呼ばれる。メインアクターの閉包にしない（Swift 6 は別のスレッドで呼ばれると止まる）
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue, reader: Self.reader(for: collector))
        }
        collector.watch()
    }

    /// 受け取りの閉包。メインアクターから切り離して作る
    nonisolated private static func reader(for collector: Collector) -> @Sendable (URL, (any Error)?) -> Void {
        { url, error in collector.add(error == nil ? url : nil) }
    }

    /// 届いたファイルを数え、全部そろうか時間切れで 1 回だけ返す。受け取りの列（別のスレッド）とメインの両方から呼ばれる
    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        private var received = 0
        private var done = false
        private var lastArrival = Date()
        private let started = Date()
        private let expected: Int
        private let completion: @MainActor ([URL]) -> Void

        init(expected: Int, completion: @escaping @MainActor ([URL]) -> Void) {
            self.expected = expected
            self.completion = completion
        }

        func add(_ url: URL?) {
            lock.lock()
            if let url { urls.append(url) }
            received += 1
            lastArrival = Date()
            let complete = received >= expected
            lock.unlock()
            if complete { finish() }
        }

        /// 届くのが止まったら（idleTimeout）、または上限（maxWait）で、届いた分だけで終える
        func watch() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
                lock.lock()
                let finished = done
                let idle = Date().timeIntervalSince(lastArrival)
                let total = Date().timeIntervalSince(started)
                lock.unlock()
                guard !finished else { return }
                if idle >= PromisedFiles.idleTimeout || total >= PromisedFiles.maxWait { finish() } else { watch() }
            }
        }

        func finish() {
            lock.lock()
            guard !done else { lock.unlock(); return }
            done = true
            let result = urls
            lock.unlock()
            let completion = completion
            DispatchQueue.main.async { MainActor.assumeIsolated { completion(result) } }
        }
    }
}
