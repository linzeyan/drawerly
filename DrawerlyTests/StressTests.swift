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
    private static let inventory: Inventory = {
        // On disk: in memory, photos are not kept outside the rows and every fetch copies them.
        let model = Persistence(inMemory: true).container.managedObjectModel
        let container = NSPersistentContainer(name: "Stress", managedObjectModel: model)
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)/Stress.sqlite")
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: url)]
        container.loadPersistentStores { _, error in precondition(error == nil) }
        SampleData.seedStress(Inventory(context: container.viewContext))
        let reader = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        reader.persistentStoreCoordinator = container.persistentStoreCoordinator
        return Inventory(context: reader)
    }()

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
