import CoreData
import Foundation
import Testing
import UIKit

@testable import Drawerly

/// Main-thread work over 310 locations and 2,000 items, one `PERF` line each.
/// Opt-in: docs/scripts/stress.sh.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["STRESS"] != nil))
struct StressTests {
    private static let inventory = stressInventory(.usual)

    static func stressInventory(_ size: SampleData.StressSize) -> Inventory {
        // On disk: in memory, photos are not kept outside the rows and every fetch copies them.
        let model = Persistence(inMemory: true).container.managedObjectModel
        let container = NSPersistentContainer(name: "Stress", managedObjectModel: model)
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/Stress.sqlite")
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        container.loadPersistentStores { _, error in precondition(error == nil) }
        SampleData.seedStress(Inventory(context: container.viewContext), size: size)
        let reader = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        reader.persistentStoreCoordinator = container.persistentStoreCoordinator
        return Inventory(context: reader)
    }

    private func measure<T>(_ name: String, rounds: Int = 5, _ work: () throws -> T) rethrows -> T {
        var times: [Double] = []
        var result = try work()
        for _ in 0..<rounds {
            let start = ContinuousClock.now
            result = try work()
            times.append((ContinuousClock.now - start) / .milliseconds(1))
        }
        times.sort()
        print("PERF \(name)\t\(String(format: "%.2f\t%.2f", times[times.count / 2], times[times.count - 1]))")
        return result
    }

    @Test func search() {
        let inventory = Self.inventory
        for (query, count) in [("電", 1000), ("電池", 200), ("電池 0010", 1), ("a12", 1), ("櫃子 3", 0)] {
            let found = measure("search \(query)") {
                Search.rank(inventory.allItems().map(SearchCandidates.item), query: query)
            }
            let places = measure("search places \(query)") {
                Search.rank(inventory.allLocations().map(SearchCandidates.location), query: query)
            }
            print("PERF found \(query)\t\(found.count)\t\(places.count)")
            #expect(found.count + places.count >= min(count, 1))
        }
    }

    @Test func labels() async throws {
        let entries = measure("label entries") { LabelPDF.entries(Self.inventory.allLocations()) }
        for preset in [LabelSheetPreset.all[0], LabelSheetPreset.all[2]] {
            let start = ContinuousClock.now
            let data = try await LabelPDF.render(entries, layout: preset.layout, skipping: 0)
            let ms = (ContinuousClock.now - start) / .milliseconds(1)
            print("PERF pdf \(entries.count) labels, \(preset.layout.perPage) a page\t\(ms)")
            #expect(!data.isEmpty)
        }
        _ = measure("one qr") { QRCode.modules(for: entries[0].url.absoluteString) }
    }

    @Test func codes() {
        let codes = measure("all codes") { Self.inventory.allCodes() }
        _ = measure("next code") { ShortCode.next(after: codes) }
    }

    @Test func reminders() {
        let snapshots = measure("reminder snapshots") { Self.inventory.allItems().map(\.reminderSnapshot) }
        _ = measure("reminder plan") { ReminderPlanner.plan(snapshots, now: .now, alreadyNotified: []) }
    }

    @Test func spotlight() {
        let store = Self.inventory.context.persistentStoreCoordinator!
        let entries = measure("snapshot in a new context") {
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = store
            return StoreObserver.snapshot(of: context).entries
        }
        #expect(entries.count == 2310)
        let first = measure("spotlight changes, all new") { SpotlightIndexer.changes(from: [:], to: entries) }
        let again = measure("spotlight changes, none") { SpotlightIndexer.changes(from: first.current, to: entries) }
        #expect(first.changed.count == entries.count && again.changed.isEmpty && again.removed.isEmpty)
    }

    @Test func photos() throws {
        let camera = SampleData.stressImage(1, size: CGSize(width: 4032, height: 3024))
        let encoded = try #require(measure("encode 12 MP photo") { PhotoProcessing.encode(camera) })
        _ = measure("decode thumbnail") { UIImage(data: encoded.thumbnail)?.preparingForDisplay() }
        _ = measure("decode full") { UIImage(data: encoded.full)?.preparingForDisplay() }
        print("PERF photo bytes\t\(encoded.full.count)\t\(encoded.thumbnail.count)")
    }
}

/// The same work on libraries a few times larger: 5,000 items with photos (2,000 in one drawer)
/// and 1,000 drawers. One JSON line each, with the memory it took. Opt-in: docs/scripts/stress.sh.
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["STRESS"] != nil))
struct LargeStressTests {
    private static let large = StressTests.stressInventory(.large)
    private static let drawers = StressTests.stressInventory(.drawers)

    /// A context that has read nothing yet, as after a launch.
    private func fresh(_ inventory: Inventory) -> Inventory {
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = inventory.context.persistentStoreCoordinator
        return Inventory(context: context)
    }

    /// Its own stack over the same file: the coordinator has no rows cached either.
    private func cold(_ inventory: Inventory) throws -> Inventory {
        let store = inventory.context.persistentStoreCoordinator!
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: store.managedObjectModel)
        _ = try coordinator.addPersistentStore(type: .sqlite, at: #require(store.persistentStores.first?.url))
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        context.automaticallyMergesChangesFromParent = true
        return Inventory(context: context)
    }

    private func measure<T>(
        _ name: String, rounds: Int = 5, n: Int, _ work: () async throws -> T
    ) async rethrows -> T {
        let begin = Footprint.now
        let sampler = Footprint()
        var times: [Double] = []
        var result: T?
        for _ in 0..<rounds {
            let start = ContinuousClock.now
            result = try await work()
            times.append((ContinuousClock.now - start) / .milliseconds(1))
        }
        let peak = sampler.stop()
        let first = times[0]
        times.sort()
        let line = String(
            format: "\"ms\":%.2f,\"first_ms\":%.2f,\"max\":%.2f,\"mb_begin\":%.1f,\"mb_peak\":%.1f,\"mb_end\":%.1f",
            times[times.count / 2], first, times[times.count - 1], begin, peak, Footprint.now)
        print("PERFJSON {\"name\":\"large \(name)\",\"n\":\(n),\(line)}")
        return result!
    }

    @Test func search() async {
        let inventory = Self.large
        let (items, places) = await measure("search fetch", n: 5310) {
            (inventory.allItems(), inventory.allLocations())
        }
        #expect(items.count == 5000 && places.count == 310)
        for (query, count) in [("電", 2300), ("電池", 500), ("電池 0010", 1), ("櫃子 3", 400)] {
            let found = await measure("search \(query)", n: 5310) {
                Search.rank(items.map(SearchCandidates.item), query: query).count
                    + Search.rank(places.map(SearchCandidates.location), query: query).count
            }
            #expect(found >= count)
        }
    }

    @Test func openDrawer() async throws {
        for size in [Self.large, Self.drawers] {
            let codes = try await measure(
                "all codes, \(size.allLocations().count) places", n: size.allLocations().count
            ) { try cold(size).allCodes() }
            #expect(codes.count >= 310)
        }
        let id = try #require(Self.large.allLocations().first { $0.items?.count == 2000 }?.uuid)
        let first = try await measure("open a drawer, not read yet", n: 2000) {
            let inventory = try cold(Self.large)
            return try inventory.context.fetch(Item.fetchInOrder(inLocation: id)).map(\.name).count
        }
        #expect(first == 2000)
    }

    @Test func labels() async throws {
        let entries = await measure("label entries", n: 1110) { LabelPDF.entries(Self.drawers.allLocations()) }
        #expect(entries.count == 1110)
        for preset in [LabelSheetPreset.all[0], LabelSheetPreset.all[2]] {
            let data = try await measure("pdf, \(preset.layout.perPage) a page", rounds: 3, n: 1110) {
                try await LabelPDF.render(entries, layout: preset.layout, skipping: 0)
            }
            let pages = CGPDFDocument(CGDataProvider(data: data as CFData)!)?.numberOfPages
            #expect(pages == (1110 + preset.layout.perPage - 1) / preset.layout.perPage)
        }
    }

    @Test func observer() async {
        let store = Self.large.context.persistentStoreCoordinator!
        let entries = await measure("snapshot in a new context", n: 5310) {
            let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
            context.persistentStoreCoordinator = store
            return StoreObserver.snapshot(of: context).entries
        }
        let changes = await measure("spotlight changes", n: 5310) { SpotlightIndexer.changes(from: [:], to: entries) }
        #expect(changes.changed.count == 5310)
    }

    @Test func keepContents() async throws {
        let inventory = try cold(StressTests.stressInventory(.large))
        let drawer = try #require(inventory.allLocations().first { $0.items?.count == 2000 })
        let cabinet = try #require(drawer.parent)
        await measure("delete a place, keep its items", rounds: 1, n: 2000) {
            await inventory.delete(drawer, .moveContentsUp)
        }
        #expect(cabinet.items?.count == 2000)
    }

    /// Last: it changes the library.
    @Test func zChange() async throws {
        let inventory = fresh(Self.large)
        let drawer = try #require(inventory.allLocations().first { $0.items?.count == 2000 })
        await measure("add 200 photos", rounds: 1, n: 200) {
            await SampleData.addPhotos(200, to: drawer, inventory)
        }
        #expect(drawer.items?.count == 2200)
        let reader = try cold(Self.large)
        let place = try #require(reader.location(with: drawer.uuid!))
        #expect(place.items?.map(\.name).count == 2200)
        await measure("delete a place", rounds: 1, n: 2200) { await reader.delete(place, .deleteContents) }
        #expect(fresh(Self.large).allItems().count == 3000)
    }
}

/// Memory of this process in MB; an instance keeps the highest value until `stop()`.
private final class Footprint: @unchecked Sendable {
    private let lock = NSLock()
    private var peak = Footprint.now
    private var running = true

    init() {
        Thread.detachNewThread { [self] in
            while lock.withLock({ running }) {
                let value = Footprint.now
                lock.withLock { peak = max(peak, value) }
                usleep(2000)
            }
        }
    }

    func stop() -> Double {
        lock.withLock {
            running = false
            return max(peak, Footprint.now)
        }
    }

    static var now: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(task_self_trap(), task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return status == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }
}
