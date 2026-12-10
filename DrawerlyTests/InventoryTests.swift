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

    @Test func deletingAndKeepingContentsHandsThemToTheParent() {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        let box = inventory.addLocation(name: "收納盒", parent: wardrobe)
        let scarf = inventory.addItem(name: "圍巾", in: wardrobe)

        inventory.delete(wardrobe, .moveContentsUp)

        #expect(box.parent == bedroom)
        #expect(scarf.location == bedroom)
        #expect(!scarf.isDeleted)
    }

    @Test func aTopLevelLocationWithItemsCannotHandThemUp() {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let passport = inventory.addItem(name: "護照", in: bedroom)

        #expect(!inventory.canMoveContentsUp(bedroom))
        inventory.delete(bedroom, .moveContentsUp)
        #expect(passport.location == bedroom, "items must never end up with no location: nothing lists them")
    }

    @Test func deletingWithContentsRemovesTheWholeBranch() {
        let bedroom = inventory.addLocation(name: "主臥", parent: nil)
        let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
        inventory.addItem(name: "圍巾", in: wardrobe)

        inventory.delete(bedroom, .deleteContents)

        #expect(inventory.allLocations().isEmpty)
        #expect(inventory.allItems().isEmpty)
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
}
