import CoreData

enum LocationDeletion {
    case moveContentsUp
    case deleteContents
}

@MainActor
struct Inventory {
    let context: NSManagedObjectContext

    @discardableResult
    func addLocation(name: String, parent: Location?, code: String? = nil) -> Location {
        let location = Location(context: context)
        assignStore(location, alongside: parent)
        location.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        location.code = code ?? ShortCode.next(after: allCodes())
        location.parent = parent
        save()
        return location
    }

    @discardableResult
    func addItem(name: String, in location: Location) -> Item {
        let item = Item(context: context)
        assignStore(item, alongside: location)
        item.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        item.location = location
        save()
        return item
    }

    func canMove(_ location: Location, to destination: Location?) -> Bool {
        guard let destination else { return true }
        return destination != location && !destination.isDescendant(of: location)
            && sameStore(location, destination)
    }

    func canMove(_ item: Item, to destination: Location) -> Bool {
        sameStore(item, destination)
    }

    private func sameStore(_ a: NSManagedObject, _ b: NSManagedObject) -> Bool {
        a.objectID.persistentStore == b.objectID.persistentStore
    }

    private func assignStore(_ object: NSManagedObject, alongside neighbor: NSManagedObject?) {
        guard let store = neighbor?.objectID.persistentStore else { return }
        context.assign(object, to: store)
    }

    func move(_ location: Location, to destination: Location?) {
        guard canMove(location, to: destination) else { return }
        location.parent = destination
        location.updatedAt = .now
        save()
    }

    func move(_ item: Item, to destination: Location) {
        guard canMove(item, to: destination) else { return }
        item.location = destination
        item.updatedAt = .now
        save()
    }

    func canMoveContentsUp(_ location: Location) -> Bool {
        location.parent != nil || (location.items ?? []).isEmpty
    }

    @discardableResult
    func delete(_ location: Location, _ mode: LocationDeletion) async -> Bool {
        if mode == .moveContentsUp, !canMoveContentsUp(location) { return false }
        let id = location.objectID
        let worker = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        worker.persistentStoreCoordinator = context.persistentStoreCoordinator
        worker.mergePolicy = context.mergePolicy
        worker.transactionAuthor = context.transactionAuthor
        let deleted = await worker.perform {
            do {
                guard let location = try worker.existingObject(with: id) as? Location else { return false }
                switch mode {
                case .moveContentsUp:
                    for child in location.children ?? [] { child.parent = location.parent }
                    for item in location.items ?? [] { item.location = location.parent }
                    worker.delete(location)
                case .deleteContents:
                    Self.deleteTree(location, in: worker)
                }
                try worker.save()
                return true
            } catch {
                return false
            }
        }
        save()
        return deleted
    }

    func delete(_ item: Item) {
        context.delete(item)
        save()
    }

    func location(with uuid: UUID) -> Location? {
        let request = NSFetchRequest<Location>(entityName: "Location")
        request.predicate = NSPredicate(format: "uuid == %@", uuid as CVarArg)
        request.fetchLimit = 1
        return try? context.fetch(request).first
    }

    func item(with uuid: UUID) -> Item? {
        let request = NSFetchRequest<Item>(entityName: "Item")
        request.predicate = NSPredicate(format: "uuid == %@", uuid as CVarArg)
        request.fetchLimit = 1
        return try? context.fetch(request).first
    }

    func allLocations() -> [Location] {
        (try? context.fetch(Location.fetchWithoutPhotos())) ?? []
    }

    func allItems() -> [Item] {
        (try? context.fetch(Item.fetchWithoutPhotos())) ?? []
    }

    func allCodes() -> Set<String> {
        Set(allLocations().map(\.code))
    }

    func save() {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            context.rollback()
            assertionFailure("Saving failed: \(error)")
        }
    }

    nonisolated private static func deleteTree(_ location: Location, in context: NSManagedObjectContext) {
        for child in location.children ?? [] { deleteTree(child, in: context) }
        for item in location.items ?? [] { context.delete(item) }
        context.delete(location)
    }
}
