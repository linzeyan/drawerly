import CoreData
import Foundation
import Testing

@testable import Drawerly

@MainActor
struct InventoryTests {
    let inventory = Inventory(context: Persistence(inMemory: true).viewContext)

    @Test func newLocationsGetTheNextFreeCode() {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        #expect(bedroom.code == "A-01")
        #expect(wardrobe.code == "A-02")
    }

    @Test func aLocationCannotMoveIntoItsOwnSubtree() {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let drawer = inventory.addLocation(name: "抽屜", parent: wardrobe)

        inventory.move(bedroom, to: drawer)
        #expect(bedroom.parent == nil, "a cycle would make the whole branch unreachable from the sidebar")
        #expect(!inventory.canMove(bedroom, to: bedroom))
        #expect(inventory.canMove(drawer, to: nil))
    }

    @Test func deletingAndKeepingContentsHandsThemToTheParent() async {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let box = inventory.addLocation(name: "收納盒", parent: wardrobe)
        let scarf = inventory.addItem(name: "圍巾", in: wardrobe)

        await inventory.delete(wardrobe, .moveContentsUp)

        #expect(box.parent == bedroom)
        #expect(scarf.location == bedroom)
        #expect(!scarf.isDeleted)
    }

    @Test func aTopLevelLocationWithItemsCannotHandThemUp() async {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let passport = inventory.addItem(name: "護照", in: bedroom)

        #expect(!inventory.canMoveContentsUp(bedroom))
        await inventory.delete(bedroom, .moveContentsUp)
        #expect(passport.location == bedroom, "items must never end up with no location: nothing lists them")
    }

    @Test func deletingWithContentsRemovesTheWholeBranch() async {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        inventory.addItem(name: "圍巾", in: wardrobe)

        await inventory.delete(bedroom, .deleteContents)

        #expect(inventory.allLocations().isEmpty)
        #expect(inventory.allItems().isEmpty)
        #expect(!inventory.context.hasChanges, "a pending deletion keeps every deleted photo in memory")
    }

    @Test func listsAreSortedTheWayPeopleCount() throws {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil, code: "A-10")
        inventory.addLocation(name: "廚房", parent: nil, code: "A-2")
        inventory.addLocation(name: "衣櫃 10", parent: bedroom, code: "B-1")
        inventory.addLocation(name: "衣櫃 9", parent: bedroom, code: "B-1")
        let names = [
            "電池 10", "電池 9", "Usb", "usa", "ａ4 紙", "A4 紙", "é", "f", "1", "２", "10", "羊毛圍巾", "一號電池 0010",
            "一號電池 2", "螺絲", "(中) 垃圾袋", "-線", "カメラ", "🔋", "a b", "ab", "抽屜",
        ]
        for name in names { inventory.addItem(name: name, in: bedroom) }

        let places = try inventory.context.fetch(Location.fetchInOrder()).map(\.name)
        #expect(places == ["廚房", "主臥", "衣櫃 9", "衣櫃 10"])
        let id = try #require(bedroom.uuid)
        let things = try inventory.context.fetch(Item.fetchInOrder(inLocation: id)).map(\.name)
        #expect(things == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }

    @Test func aScannedLabelFindsItsLocation() throws {
        let drawer = inventory.addLocation(name: "抽屜", parent: nil)
        let url = DrawerlyLink.url(for: try #require(drawer.uuid))
        let id = try #require(DrawerlyLink.locationID(from: url))
        #expect(inventory.location(with: id) == drawer)
    }
}

@MainActor
struct RouterTests {
    let inventory = Inventory(context: Persistence(inMemory: true).viewContext)

    @Test func openingANestedLocationBuildsTheWholePath() throws {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let drawer = inventory.addLocation(name: "抽屜", parent: wardrobe)
        let router = Router()

        router.open(try #require(drawer.uuid), in: inventory)

        #expect(router.root == bedroom.uuid)
        #expect(router.path == [wardrobe.uuid, drawer.uuid].compactMap { $0 })
        #expect(!router.missingLink)
    }

    @Test func anUnknownLabelRaisesTheMissingAlert() {
        let router = Router()
        router.open(UUID(), in: inventory)
        #expect(router.missingLink)
        #expect(router.root == nil)
    }

    @Test func aPlaceIsMarkedAsDeletingUntilItIsGone() async {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let id = wardrobe.objectID
        let router = Router()

        let deletion = router.delete(wardrobe, .deleteContents, in: inventory)
        #expect(router.deleting == [id], "the row must stop taking taps before the store is done")

        await deletion.value
        #expect(router.deleting.isEmpty)
        #expect(bedroom.sortedChildren.isEmpty, "unmarking before the row is gone would flash it back")
        #expect(!router.deletionFailed)
    }

    @Test func aFailedDeletionKeepsThePlaceAndSaysSo() async throws {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        inventory.addItem(name: "護照", in: bedroom)
        let store = try #require(bedroom.objectID.persistentStore)
        store.isReadOnly = true
        let router = Router()

        await router.delete(bedroom, .deleteContents, in: inventory).value

        #expect(router.deleting.isEmpty, "the row has to work again")
        #expect(router.deletionFailed)
        #expect(inventory.allLocations() == [bedroom])
        #expect(inventory.allItems().count == 1)
        #expect(!inventory.context.hasChanges)
    }
}
