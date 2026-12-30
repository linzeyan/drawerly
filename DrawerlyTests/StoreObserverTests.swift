import CoreData
import Testing

@testable import Drawerly

@MainActor
struct StoreObserverTests {
    let inventory = Inventory(context: Persistence(inMemory: true).viewContext)

    private var entries: [SpotlightEntry] { StoreObserver.snapshot(of: inventory.context).entries }

    /// Spotlight shows where a thing is, so moving or renaming a cabinet has to update everything
    /// in it, and nothing else: indexing it all on every edit costs seconds in a large home.
    @Test func onlyWhatAChangeTouchesIsIndexedAgain() async throws {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let kitchen = inventory.addLocation(name: "廚房", parent: nil)
        inventory.addItem(name: "圍巾", in: wardrobe)
        inventory.addItem(name: "保鮮膜", in: kitchen)
        let first = SpotlightIndexer.changes(from: [:], to: entries)
        #expect(first.changed.count == 5)
        #expect(SpotlightIndexer.changes(from: first.current, to: entries).changed.isEmpty)

        wardrobe.name = "大衣櫃"
        inventory.save()
        let renamed = SpotlightIndexer.changes(from: first.current, to: entries)
        #expect(Set(renamed.changed.map(\.title)) == ["大衣櫃", "圍巾"])

        await inventory.delete(wardrobe, .deleteContents)
        let deleted = SpotlightIndexer.changes(from: renamed.current, to: entries)
        #expect(deleted.changed.isEmpty && deleted.removed.count == 2)
    }

    @Test func aNewPhotoIsIndexedAgain() {
        let item = inventory.addItem(name: "護照", in: inventory.addLocation(name: "主臥", parent: nil))
        let first = SpotlightIndexer.changes(from: [:], to: entries)
        item.updatedAt = item.updatedAt?.addingTimeInterval(1)
        inventory.save()
        #expect(SpotlightIndexer.changes(from: first.current, to: entries).changed.map(\.title) == ["護照"])
    }
}
