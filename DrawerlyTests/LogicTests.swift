import Foundation
import Testing

@testable import Drawerly

struct ShortCodeTests {
    @Test func skipsCodesInUseIgnoringCaseAndWidth() {
        #expect(ShortCode.next(after: []) == "A-01")
        #expect(ShortCode.next(after: ["a-01", "Ａ-02"]) == "A-03")
    }

    @Test func movesToTheNextLetterAndSkipsIAndO() {
        let fullA = Set((1...99).map { String(format: "A-%02d", $0) })
        #expect(ShortCode.next(after: fullA) == "B-01")
        let upToH = Set("ABCDEFGH".flatMap { letter in (1...99).map { String(format: "\(letter)-%02d", $0) } })
        #expect(ShortCode.next(after: upToH) == "J-01", "I and O read as 1 and 0 on a printed label")
    }
}

struct DrawerlyLinkTests {
    @Test func roundTripsALocationID() {
        let id = UUID()
        #expect(DrawerlyLink.locationID(from: DrawerlyLink.url(for: id)) == id)
    }

    @Test func rejectsAnythingThatIsNotALocationLink() {
        #expect(DrawerlyLink.locationID(from: "https://example.com/loc/\(UUID().uuidString)") == nil)
        #expect(DrawerlyLink.locationID(from: "drawerly://item/\(UUID().uuidString)") == nil)
        #expect(DrawerlyLink.locationID(from: "drawerly://loc/not-a-uuid") == nil)
        #expect(DrawerlyLink.locationID(from: "hello") == nil)
    }

    @Test func toleratesWhitespaceAndCaseFromScanners() {
        let id = UUID()
        #expect(DrawerlyLink.locationID(from: " DRAWERLY://LOC/\(id.uuidString.lowercased())\n") == id)
    }
}

struct SearchTests {
    private func candidate(_ name: String, _ others: [String] = []) -> Search.Candidate<String> {
        Search.Candidate(payload: name, name: name, otherFields: others)
    }

    @Test func everyTermMustMatchSomewhere() {
        let results = Search.rank(
            [candidate("三號電池", ["廚房 › 雜物抽屜"]), candidate("四號電池", ["書房"])],
            query: "電池 廚房")
        #expect(results == ["三號電池"])
    }

    @Test func nameMatchesRankAbovePathMatches() {
        let results = Search.rank(
            [candidate("充電線", ["電池盒"]), candidate("電池", []), candidate("備用電池組", [])],
            query: "電池")
        #expect(results == ["電池", "備用電池組", "充電線"])
    }

    @Test func ignoresCaseAndFullWidth() {
        #expect(Search.rank([candidate("USB 隨身碟")], query: "ｕｓｂ") == ["USB 隨身碟"])
    }

    @Test func emptyQueryReturnsNothing() {
        #expect(Search.rank([candidate("電池")], query: "  ").isEmpty)
    }
}
