import CoreData
import Foundation
import Observation

@MainActor
@Observable
final class Router {
    var root: UUID?
    var path: [UUID] = []
    var missingLink = false
    private(set) var deleting: Set<NSManagedObjectID> = []
    var deletionFailed = false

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

    @discardableResult
    func delete(_ location: Location, _ mode: LocationDeletion, in inventory: Inventory) -> Task<Void, Never> {
        let id = location.objectID
        deleting.insert(id)
        leave(location)
        return Task {
            if await !inventory.delete(location, mode) { deletionFailed = true }
            deleting.remove(id)
        }
    }
}
