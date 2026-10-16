import AppKit
import UniformTypeIdentifiers

/// ファイルプロミスで届くドラッグ（写真 App の写真、Safari の画像、Mail のメッセージ）。
/// 実際のファイルはドロップのあとで書き出される。投げるたびに受け取り用のフォルダを 1 つ作って、そこに受ける。
/// ノッチ（DropCatcherView）と扇（FanTileView）の両方で使う。
/// 受け取ったファイルはポケットが指している間は消さない。Received/ の片付けはまだしていない。
enum PromisedFiles {
    /// 受け取りを待つ時間。届いた分だけで先へ進む
    static let timeout: TimeInterval = 10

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

    /// 全部届いたら（または timeout で、届いた分だけ）、ファイルの URL をメインで返す。1 つも届かなければ空
    @MainActor
    static func receive(_ receivers: [NSFilePromiseReceiver], completion: @escaping @MainActor ([URL]) -> Void) {
        let folder = AppPaths.support.appendingPathComponent("Received/\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            completion([])
            return
        }
        let expected = receivers.reduce(0) { $0 + max(1, $1.fileTypes.count) }
        let collector = Collector(expected: expected, completion: completion)
        let queue = OperationQueue()
        queue.qualityOfService = .userInitiated
        for receiver in receivers {
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { url, error in
                collector.add(error == nil ? url : nil)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { collector.finish() }
    }

    /// 届いたファイルを数え、全部そろうか時間切れで 1 回だけ返す。受け取りの列（別のスレッド）とメインの両方から呼ばれる
    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        private var received = 0
        private var done = false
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
            let complete = received >= expected
            lock.unlock()
            if complete { finish() }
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
