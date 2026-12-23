import CoreData
import CoreSpotlight
import CryptoKit
import UniformTypeIdentifiers

@MainActor
final class StoreObserver {
    private let container: NSPersistentContainer
    private var pending: Task<Void, Never>?
    private var token: NSObjectProtocol?
    private var recovery: SpotlightRecovery?

    init(container: NSPersistentContainer) {
        self.container = container
    }

    func start() {
        token = NotificationCenter.default.addObserver(
            forName: .NSManagedObjectContextObjectsDidChange, object: container.viewContext, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        }
        recovery = SpotlightRecovery { [weak self] in
            SpotlightIndexer.forget()
            await self?.refresh()
        }
        CSSearchableIndex.default().indexDelegate = recovery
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
        let reader = container.newBackgroundContext()
        let (reminders, entries) = await reader.perform { Self.snapshot(of: reader) }
        await ReminderScheduler.refresh(reminders)
        await SpotlightIndexer.update(entries, from: reader)
    }

    nonisolated static func snapshot(
        of context: NSManagedObjectContext
    ) -> (reminders: [ReminderPlanner.ItemSnapshot], entries: [SpotlightEntry]) {
        let items = (try? context.fetch(Item.fetchWithoutPhotos())) ?? []
        let locations = (try? context.fetch(Location.fetchWithoutPhotos())) ?? []
        return (
            items.map(\.reminderSnapshot),
            items.compactMap(SpotlightEntry.init(item:)) + locations.compactMap(SpotlightEntry.init(location:))
        )
    }
}

private final class SpotlightRecovery: NSObject, CSSearchableIndexDelegate {
    private let rebuild: @Sendable () async -> Void

    init(rebuild: @escaping @Sendable () async -> Void) {
        self.rebuild = rebuild
    }

    func searchableIndex(
        _ searchableIndex: CSSearchableIndex,
        reindexAllSearchableItemsWithAcknowledgementHandler done: @escaping () -> Void
    ) {
        nonisolated(unsafe) let done = done
        Task { [rebuild] in
            await rebuild()
            done()
        }
    }

    func searchableIndex(
        _ searchableIndex: CSSearchableIndex, reindexSearchableItemsWithIdentifiers identifiers: [String],
        acknowledgementHandler done: @escaping () -> Void
    ) {
        self.searchableIndex(searchableIndex, reindexAllSearchableItemsWithAcknowledgementHandler: done)
    }
}

extension Item {
    var reminderSnapshot: ReminderPlanner.ItemSnapshot {
        ReminderPlanner.ItemSnapshot(
            id: uuid ?? UUID(), locationID: location?.uuid, name: name, path: pathText, quantity: quantity,
            lowStockThreshold: lowStockThreshold, expiresAt: expiresAt)
    }
}

struct SpotlightEntry: Sendable {
    let id: String
    let domain: String
    let title: String
    let text: String
    let keywords: [String]
    let updatedAt: Date?
    let source: NSManagedObjectID

    init?(item: Item) {
        guard let uuid = item.uuid else { return nil }
        id = SpotlightIndexer.itemPrefix + uuid.uuidString
        domain = "item"
        title = item.name
        text = [item.location.map { "\($0.code) · \($0.pathText)" }, item.note]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        keywords = item.tagList + [item.location?.code].compactMap { $0 }
        updatedAt = item.updatedAt
        source = item.objectID
    }

    init?(location: Location) {
        guard let uuid = location.uuid else { return nil }
        id = SpotlightIndexer.locationPrefix + uuid.uuidString
        domain = "location"
        title = location.name
        text = [location.code + " · " + location.pathText, location.note]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        keywords = [location.code]
        updatedAt = location.updatedAt
        source = location.objectID
    }

    var fingerprint: String {
        let content = [title, text, "\(updatedAt?.timeIntervalSince1970 ?? 0)"] + keywords
        return SHA256.hash(data: Data(content.joined(separator: "\u{1F}").utf8)).description
    }
}

enum SpotlightIndexer {
    static let itemPrefix = "item:"
    static let locationPrefix = "loc:"
    static let batchSize = 100

    private static let indexedURL = URL.cachesDirectory.appending(path: "spotlight.json")

    static func changes(
        from indexed: [String: String], to entries: [SpotlightEntry]
    ) -> (changed: [SpotlightEntry], removed: [String], current: [String: String]) {
        let current = Dictionary(entries.map { ($0.id, $0.fingerprint) }, uniquingKeysWith: { $1 })
        return (
            entries.filter { indexed[$0.id] != current[$0.id] }, indexed.keys.filter { current[$0] == nil }, current
        )
    }

    static func update(_ entries: [SpotlightEntry], from context: NSManagedObjectContext) async {
        let index = CSSearchableIndex.default()
        let saved = (try? Data(contentsOf: indexedURL))
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }
        let (changed, removed, current) = changes(from: saved ?? [:], to: entries)
        guard saved == nil || !changed.isEmpty || !removed.isEmpty else { return }
        do {
            if saved == nil { try await index.deleteAllSearchableItems() }
            try await index.deleteSearchableItems(withIdentifiers: removed)
            for start in stride(from: 0, to: changed.count, by: batchSize) {
                let batch = Array(changed[start..<min(start + batchSize, changed.count)])
                let items = await context.perform {
                    defer { context.reset() }
                    return batch.map { searchableItem($0, in: context) }
                }
                try await index.indexSearchableItems(items)
            }
            try JSONEncoder().encode(current).write(to: indexedURL, options: .atomic)
        } catch {
            forget()
        }
    }

    static func forget() {
        try? FileManager.default.removeItem(at: indexedURL)
    }

    static func uuid(fromIdentifier identifier: String) -> (isItem: Bool, id: UUID)? {
        for (prefix, isItem) in [(itemPrefix, true), (locationPrefix, false)] where identifier.hasPrefix(prefix) {
            if let id = UUID(uuidString: String(identifier.dropFirst(prefix.count))) { return (isItem, id) }
        }
        return nil
    }

    private static func searchableItem(_ entry: SpotlightEntry, in context: NSManagedObjectContext) -> CSSearchableItem
    {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = entry.title
        attributes.contentDescription = entry.text
        attributes.keywords = entry.keywords
        attributes.thumbnailData = (try? context.existingObject(with: entry.source) as? Photographed)?.thumbnail
        return CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: entry.domain, attributeSet: attributes)
    }
}
