import CloudKit
import CoreData

final class Persistence: Sendable {
    static let shared = Persistence()
    static let cloudContainerID = "iCloud.com.zeyanlin.drawerly"

    nonisolated(unsafe) private static let model: NSManagedObjectModel = {
        guard let url = Bundle.main.url(forResource: "Drawerly", withExtension: "momd"),
            let model = NSManagedObjectModel(contentsOf: url)
        else { fatalError("Drawerly.momd missing from the app bundle") }
        return model
    }()

    let container: NSPersistentCloudKitContainer
    nonisolated(unsafe) private(set) var privateStore: NSPersistentStore?
    nonisolated(unsafe) private(set) var sharedStore: NSPersistentStore?

    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "Drawerly", managedObjectModel: Self.model)
        if inMemory {
            let description = NSPersistentStoreDescription(url: URL(fileURLWithPath: "/dev/null"))
            container.persistentStoreDescriptions = [description]
        } else {
            container.persistentStoreDescriptions = Self.cloudDescriptions()
        }
        container.loadPersistentStores { description, error in
            if let error { fatalError("Loading the store failed: \(error)") }
        }
        for store in container.persistentStoreCoordinator.persistentStores {
            let scope = container.persistentStoreDescriptions
                .first { $0.url == store.url }?
                .cloudKitContainerOptions?.databaseScope
            if scope == .shared { sharedStore = store } else { privateStore = store }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        container.viewContext.transactionAuthor = "app"
    }

    @MainActor var viewContext: NSManagedObjectContext { container.viewContext }

    private static func cloudDescriptions() -> [NSPersistentStoreDescription] {
        let directory = NSPersistentContainer.defaultDirectoryURL()
        return [
            description(url: directory.appending(path: "Drawerly.sqlite"), scope: .private),
            description(url: directory.appending(path: "Drawerly-shared.sqlite"), scope: .shared),
        ]
    }

    private static func description(url: URL, scope: CKDatabase.Scope) -> NSPersistentStoreDescription {
        let description = NSPersistentStoreDescription(url: url)
        let options = NSPersistentCloudKitContainerOptions(containerIdentifier: cloudContainerID)
        options.databaseScope = scope
        description.cloudKitContainerOptions = options
        description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
        description.setOption(true as NSNumber, forKey: NSPersistentStoreRemoteChangeNotificationPostOptionKey)
        return description
    }

    func isShared(_ object: NSManagedObject) -> Bool {
        guard let sharedStore else { return false }
        return object.objectID.persistentStore == sharedStore
            || ((try? container.fetchShares(matching: [object.objectID]))?.isEmpty == false)
    }

    func store(of object: NSManagedObject) -> NSPersistentStore? {
        object.objectID.persistentStore
    }
}
