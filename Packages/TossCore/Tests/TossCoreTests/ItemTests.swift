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
