import Foundation
import Observation

@MainActor
@Observable
final class Router {
    var root: UUID?
    var path: [UUID] = []
    var missingLink = false

    func open(_ location: Location) {
        let chain = (location.ancestors + [location]).compactMap(\.uuid)
        guard let first = chain.first else { return }
        root = first
        path = Array(chain.dropFirst())
    }

    func open(_ id: UUID, in inventory: Inventory) {
        guard let location = inventory.location(with: id) else {
            missingLink = true
            return
        }
        open(location)
    }

    func leave(_ location: Location) {
        guard let id = location.uuid else { return }
        if let index = path.firstIndex(of: id) {
            path.removeSubrange(index...)
        } else if root == id {
            root = nil
            path = []
        }
    }
}
