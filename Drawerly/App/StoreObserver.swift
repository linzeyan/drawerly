import CoreData
import CoreSpotlight
import UniformTypeIdentifiers

@MainActor
final class StoreObserver {
    private let context: NSManagedObjectContext
    private var pending: Task<Void, Never>?
    private var token: NSObjectProtocol?

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func start() {
        token = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextObjectsDidChange, object: context, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        }
        scheduleRefresh()
    }

    private func scheduleRefresh() {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            await self.refresh()
        }
    }

    private func refresh() async {
        let inventory = Inventory(context: context)
        let items = inventory.allItems().filter { !$0.isDeleted }
        let locations = inventory.allLocations().filter { !$0.isDeleted }
        await ReminderScheduler.refresh(items.map(\.reminderSnapshot))
        await SpotlightIndexer.replaceAll(items: items, locations: locations)
    }
}

extension Item {
    var reminderSnapshot: ReminderPlanner.ItemSnapshot {
        ReminderPlanner.ItemSnapshot(
            id: uuid ?? UUID(), locationID: location?.uuid, name: name, path: pathText, quantity: quantity,
            lowStockThreshold: lowStockThreshold, expiresAt: expiresAt)
    }
}

@MainActor
enum SpotlightIndexer {
    static let itemPrefix = "item:"
    static let locationPrefix = "loc:"

    static func replaceAll(items: [Item], locations: [Location]) async {
        let entries = items.compactMap(entry) + locations.compactMap(entry)
        let index = CSSearchableIndex.default()
        try? await index.deleteAllSearchableItems()
        try? await index.indexSearchableItems(entries)
    }

    static func uuid(fromIdentifier identifier: String) -> (isItem: Bool, id: UUID)? {
        for (prefix, isItem) in [(itemPrefix, true), (locationPrefix, false)] where identifier.hasPrefix(prefix) {
            if let id = UUID(uuidString: String(identifier.dropFirst(prefix.count))) { return (isItem, id) }
        }
        return nil
    }

    private static func entry(_ item: Item) -> CSSearchableItem? {
        guard let id = item.uuid else { return nil }
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = item.name
        attributes.contentDescription = [item.location.map { "\($0.code) · \($0.pathText)" }, item.note]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        attributes.keywords = item.tagList + [item.location?.code].compactMap { $0 }
        attributes.thumbnailData = item.thumbnail
        return CSSearchableItem(
            uniqueIdentifier: itemPrefix + id.uuidString, domainIdentifier: "item", attributeSet: attributes)
    }

    private static func entry(_ location: Location) -> CSSearchableItem? {
        guard let id = location.uuid else { return nil }
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = location.name
        attributes.contentDescription = [location.code + " · " + location.pathText, location.note]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        attributes.keywords = [location.code]
        attributes.thumbnailData = location.thumbnail
        return CSSearchableItem(
            uniqueIdentifier: locationPrefix + id.uuidString, domainIdentifier: "location", attributeSet: attributes)
    }
}
