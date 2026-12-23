import Foundation

enum Search {
    struct Candidate<Payload> {
        let payload: Payload
        let name: String
        let otherFields: [String]
    }

    static func fold(_ text: String) -> String {
        let halfwidth = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        return halfwidth.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    static func terms(_ query: String) -> [String] {
        fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    static func rank<Payload>(_ candidates: [Candidate<Payload>], query: String) -> [Payload] {
        let terms = terms(query)
        guard !terms.isEmpty else { return [] }
        var folded: [String: String] = [:]
        func foldOnce(_ text: String) -> String {
            if let known = folded[text] { return known }
            let result = fold(text)
            folded[text] = result
            return result
        }
        return candidates.compactMap { candidate -> (Payload, Int, String)? in
            let name = fold(candidate.name)
            let haystack = ([name] + candidate.otherFields.map(foldOnce)).joined(separator: "\u{1F}")
            guard terms.allSatisfy(haystack.contains) else { return nil }
            let score: Int
            if name == terms.joined(separator: " ") {
                score = 0
            } else if terms.allSatisfy(name.contains) {
                score = name.hasPrefix(terms[0]) ? 1 : 2
            } else {
                score = 3
            }
            return (candidate.payload, score, candidate.name)
        }
        .sorted { a, b in
            a.1 != b.1 ? a.1 < b.1 : a.2.localizedStandardCompare(b.2) == .orderedAscending
        }
        .map(\.0)
    }
}

@MainActor
enum SearchCandidates {
    static func item(_ item: Item) -> Search.Candidate<Item> {
        let path = item.location.map { ($0.ancestors + [$0]).flatMap { [$0.name, $0.code] } } ?? []
        return Search.Candidate(payload: item, name: item.name, otherFields: [item.tags, item.note] + path)
    }

    static func location(_ location: Location) -> Search.Candidate<Location> {
        Search.Candidate(
            payload: location, name: location.name,
            otherFields: [location.code, location.code.replacingOccurrences(of: "-", with: ""), location.note]
                + location.ancestors.map(\.name))
    }
}
