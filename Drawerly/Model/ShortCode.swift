import Foundation

enum ShortCode {
    static func next(after existing: Set<String>) -> String {
        let taken = Set(existing.map(normalize))
        for letter in "ABCDEFGHJKLMNPQRSTUVWXYZ" {
            for number in 1...99 {
                let code = "\(letter)-\(number < 10 ? "0" : "")\(number)"
                if !taken.contains(code) { return code }
            }
        }
        return "Z-\(taken.count + 1)"
    }

    static func normalize(_ code: String) -> String {
        code.trimmingCharacters(in: .whitespaces)
            .applyingTransform(.fullwidthToHalfwidth, reverse: false)?
            .uppercased() ?? code.uppercased()
    }
}
