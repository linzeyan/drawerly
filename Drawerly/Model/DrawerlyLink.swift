import Foundation

enum DrawerlyLink {
    static let scheme = "drawerly"

    static func url(for uuid: UUID) -> URL {
        URL(string: "\(scheme)://loc/\(uuid.uuidString)")!
    }

    static func locationID(from url: URL) -> UUID? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == "loc" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count == 1 else { return nil }
        return UUID(uuidString: parts[0])
    }

    static func locationID(from text: String) -> UUID? {
        URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap(locationID(from:))
    }
}
