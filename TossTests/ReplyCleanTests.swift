import XCTest
@testable import Toss

/// モデルの返事の後始末。署名の穴埋めを落とし、行の中では改行を詰める。
final class ReplyCleanTests: XCTestCase {
    func test署名の穴埋めと結びを落とす() {
        XCTAssertEqual(FoundationModelsUnderstander.cleanReply("Hi Mark,\n\nSure, I'll send it by Friday.\n\nBest,\n[Your Name]"),
                       "Hi Mark,\n\nSure, I'll send it by Friday.")
        XCTAssertEqual(FoundationModelsUnderstander.cleanReply("田中さん、承知しました。\n（あなたの名前）"), "田中さん、承知しました。")
        XCTAssertEqual(FoundationModelsUnderstander.cleanReply("Your reply: \"Sure, Thursday works.\""), "Sure, Thursday works.")
        XCTAssertEqual(FoundationModelsUnderstander.cleanReply("Hi Mark,\nSure."), "Hi Mark,\nSure.", "挨拶の行は結びではない")
    }

    func test行の中では改行を詰める() {
        let segments = Wording.glance(.draft("Hi Mark,\n\nSure, I'll send it by Friday."), item: .init(kind: .text, title: "x"), overdue: false)
        XCTAssertFalse(segments[0].text.contains("\n"))
        XCTAssertTrue(segments[0].text.contains("Hi Mark, Sure, I'll send it by Friday."))
    }
}
