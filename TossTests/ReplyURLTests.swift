import XCTest
import TossCore
@testable import Toss

/// 「メールで返信」の mailto。宛先、件名 Re:、本文に下書き。開くのはメールのアプリで、送るのは人。
final class ReplyURLTests: XCTestCase {
    func components(_ url: URL?) throws -> URLComponents {
        try XCTUnwrap(url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
    }

    func test宛先と件名と本文が入る() throws {
        let url = DestinationRunner.replyURL(to: Item.MailInfo(name: "山田 太郎", address: "taro@example.jp", subject: "見積の件"),
                                             body: "山田さん、承知しました。\n金曜までに送ります。")
        let c = try components(url)
        XCTAssertEqual(c.scheme, "mailto")
        XCTAssertEqual(c.path, "taro@example.jp")
        XCTAssertEqual(c.queryItems?.first { $0.name == "subject" }?.value, "Re: 見積の件")
        XCTAssertEqual(c.queryItems?.first { $0.name == "body" }?.value, "山田さん、承知しました。\n金曜までに送ります。")
    }

    func test件名がすでにReなら重ねない() throws {
        let c = try components(DestinationRunner.replyURL(to: Item.MailInfo(address: "a@b.com", subject: "RE: Quote"), body: "OK"))
        XCTAssertEqual(c.queryItems?.first { $0.name == "subject" }?.value, "RE: Quote")
    }

    func test件名が無ければ本文だけ() throws {
        let c = try components(DestinationRunner.replyURL(to: Item.MailInfo(address: "a@b.com"), body: "OK"))
        XCTAssertNil(c.queryItems?.first { $0.name == "subject" })
    }

    func testプラスは空白にならない() throws {
        let url = try XCTUnwrap(DestinationRunner.replyURL(to: Item.MailInfo(address: "a@b.com"), body: "1+1 = 2 & done"))
        XCTAssertTrue(url.absoluteString.contains("%2B"), url.absoluteString)
        XCTAssertEqual(try components(url).queryItems?.first { $0.name == "body" }?.value, "1+1 = 2 & done")
    }

    func test宛先をすべてとスレッドのヘッダ() throws {
        let info = Item.MailInfo(name: "Mark", address: "a@acme.com, billing@acme.com", subject: "Quote", messageID: "abc@acme.com")
        let c = try components(DestinationRunner.replyURL(to: info, body: "OK"))
        XCTAssertEqual(c.path, "a@acme.com,billing@acme.com")
        XCTAssertEqual(c.queryItems?.first { $0.name == "In-Reply-To" }?.value, "<abc@acme.com>")
        XCTAssertEqual(c.queryItems?.first { $0.name == "References" }?.value, "<abc@acme.com>")
    }

    /// 受け取りの写しの片付け。本物の Application Support には触らず、一時フォルダで確かめる
    func test指されていない受け取りの写しを消す() throws {
        let root = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("np-sweep-\(UUID().uuidString)")
        let keep = root.appendingPathComponent("keep"), drop = root.appendingPathComponent("drop")
        for f in [keep, drop] {
            try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: f.appendingPathComponent("a.png").path, contents: Data([0]))
        }
        Coordinator.sweepReceived(keeping: [keep.appendingPathComponent("a.png").path, "/elsewhere/x.pdf"], in: root)
        XCTAssertTrue(FileManager.default.fileExists(atPath: keep.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: drop.path))
        try? FileManager.default.removeItem(at: root)
    }
}
