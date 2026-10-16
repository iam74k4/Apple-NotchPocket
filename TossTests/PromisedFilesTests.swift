import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import Toss

/// ファイルプロミス（写真 App、Safari の画像、Mail と同じ仕組み）を受け取れるか。
/// 本物のドラッグの代わりに、名前付きのペーストボードにプロミスを書いて、受けるかどうかの判断を確かめる。
@MainActor
final class PromisedFilesTests: XCTestCase {
    final class Writer: NSObject, NSFilePromiseProviderDelegate {
        func filePromiseProvider(_ p: NSFilePromiseProvider, fileNameForType t: String) -> String { "receipt.png" }
        func filePromiseProvider(_ p: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void) {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            do { try rep.representation(using: .png, properties: [:])!.write(to: url); completionHandler(nil) } catch { completionHandler(error) }
        }
    }

    let writer = Writer()
    var pasteboards: [NSPasteboard] = []

    func board(_ objects: [NSPasteboardWriting]) -> NSPasteboard {
        let pb = NSPasteboard(name: NSPasteboard.Name("np-promise-test-\(UUID().uuidString)"))
        pb.clearContents()
        pb.writeObjects(objects)
        pasteboards.append(pb)
        return pb
    }

    override func tearDown() async throws {
        for pb in pasteboards { pb.releaseGlobally() }
    }

    // 受け取り（receivePromisedFiles）は本物のドラッグの中でしか動かない（名前付きのペーストボードでは、書き手が呼ばれない）。
    // 受け取りは docs/verify.md の手で確かめる。ここでは、どのペーストボードを受けるかだけを確かめる

    func testPNGのプロミスを見つける() {
        let pb = board([NSFilePromiseProvider(fileType: UTType.png.identifier, delegate: writer)])
        let receivers = PromisedFiles.receivers(in: pb)
        XCTAssertEqual(receivers.count, 1)
        XCTAssertTrue(PromisedFiles.isImage(receivers[0].fileTypes))
    }

    func test本物のファイルがあればプロミスは使わない() {
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("np-test.png")
        FileManager.default.createFile(atPath: file.path, contents: Data([0]))
        defer { try? FileManager.default.removeItem(at: file) }
        let pb = board([file as NSURL, NSFilePromiseProvider(fileType: UTType.png.identifier, delegate: writer)])
        XCTAssertTrue(PromisedFiles.receivers(in: pb).isEmpty)
    }

    func testウェブの画像はプロミスを受けリンクの文書はリンクのまま() {
        let image = board([NSFilePromiseProvider(fileType: UTType.png.identifier, delegate: writer), URL(string: "https://example.com/a.png")! as NSURL])
        XCTAssertEqual(PromisedFiles.receivers(in: image).count, 1, "Safari の画像は画像として受ける")
        let link = board([NSFilePromiseProvider(fileType: "com.apple.web-internet-location", delegate: writer), URL(string: "https://example.com/")! as NSURL])
        XCTAssertTrue(PromisedFiles.receivers(in: link).isEmpty, "リンクのプロミス（.webloc）は受けず、URL として扱う")
        XCTAssertEqual(DropCatcherView.parse(link).count, 1)
    }

    func test型の見分け() {
        XCTAssertTrue(PromisedFiles.isContent([UTType.jpeg.identifier]))
        XCTAssertTrue(PromisedFiles.isContent([UTType.pdf.identifier]))
        XCTAssertTrue(PromisedFiles.isContent(["com.apple.mail.email"]))
        XCTAssertFalse(PromisedFiles.isContent(["com.apple.web-internet-location"]))
        XCTAssertFalse(PromisedFiles.isImage([UTType.pdf.identifier]))
    }
}
