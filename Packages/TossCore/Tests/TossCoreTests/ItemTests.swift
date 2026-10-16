import Foundation
import Testing
@testable import TossCore

struct ItemURLTests {
    @Test func bareURLIsLink() {
        #expect(Item.urlInText("  https://developer.apple.com/documentation/foundationmodels \n") != nil)
        #expect(Item.urlInText("http://example.com") != nil)
    }
    @Test func sentencesAndOtherSchemesAreText() {
        #expect(Item.urlInText("見てください https://example.com") == nil)
        #expect(Item.urlInText("mailto:a@b.c") == nil)
        #expect(Item.urlInText("toss://pocket") == nil)
        #expect(Item.urlInText("田中です。") == nil)
    }
}

struct ItemBookmarkTests {
    @Test func oldSavesWithoutBookmarkStillDecode() throws {
        let item = Item.file(path: "/tmp/a.pdf", byteCount: 10)
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as! [String: Any]
        json.removeValue(forKey: "bookmark")
        let decoded = try JSONDecoder().decode(Item.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.bookmark == nil)
        #expect(decoded.path == "/tmp/a.pdf")
    }

    @Test func bookmarkRoundTrips() throws {
        var item = Item.file(path: "/tmp/a.pdf")
        item.bookmark = Data([1, 2, 3])
        let decoded = try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(item))
        #expect(decoded.bookmark == Data([1, 2, 3]))
    }
}

struct ItemDoneTests {
    @Test func oldSavesWithoutDoneAtStillDecode() throws {
        let item = Item.text("やること")!
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as! [String: Any]
        json.removeValue(forKey: "doneAt")
        let decoded = try JSONDecoder().decode(Item.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.doneAt == nil)
    }
}
