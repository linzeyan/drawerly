import CoreData

@objc(Location)
final class Location: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var name: String
    @NSManaged var note: String
    @NSManaged var code: String
    @NSManaged var photo: Data?
    @NSManaged var thumbnail: Data?
    @NSManaged var createdAt: Date?
    @NSManaged var updatedAt: Date?
    @NSManaged var parent: Location?
    @NSManaged var children: Set<Location>?
    @NSManaged var items: Set<Item>?

    override func awakeFromInsert() {
        super.awakeFromInsert()
        uuid = UUID()
        let now = Date.now
        createdAt = now
        updatedAt = now
    }

    var ancestors: [Location] {
        var chain: [Location] = []
        var node = parent
        while let current = node {
            chain.insert(current, at: 0)
            node = current.parent
        }
        return chain
    }

    var sortedChildren: [Location] {
        (children ?? []).sorted(by: Location.displayOrder)
    }

    func isDescendant(of other: Location) -> Bool {
        var node = parent
        while let current = node {
            if current == other { return true }
            node = current.parent
        }
        return false
    }

    static func fetchInOrder() -> NSFetchRequest<Location> {
        let request = fetchWithoutPhotos()
        request.sortDescriptors = ["code", "name"].map {
            NSSortDescriptor(key: $0, ascending: true, selector: #selector(NSString.localizedStandardCompare(_:)))
        }
        return request
    }

    static func displayOrder(_ a: Location, _ b: Location) -> Bool {
        if a.code != b.code {
            return a.code.localizedStandardCompare(b.code) == .orderedAscending
        }
        return a.name.localizedStandardCompare(b.name) == .orderedAscending
    }
}

@objc(Item)
final class Item: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var name: String
    @NSManaged var note: String
    @NSManaged var tags: String
    @NSManaged var photo: Data?
    @NSManaged var thumbnail: Data?
    @NSManaged var quantity: Int64
    @NSManaged var lowStockThreshold: Int64
    @NSManaged var expiresAt: Date?
    @NSManaged var createdAt: Date?
    @NSManaged var updatedAt: Date?
    @NSManaged var location: Location?

    override func awakeFromInsert() {
        super.awakeFromInsert()
        uuid = UUID()
        let now = Date.now
        createdAt = now
        updatedAt = now
    }

    var tagList: [String] { Item.parseTags(tags) }

    static func parseTags(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "、" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    static func fetchInOrder(inLocation id: UUID) -> NSFetchRequest<Item> {
        let request = fetchWithoutPhotos()
        request.predicate = NSPredicate(format: "location.uuid == %@", id as CVarArg)
        request.sortDescriptors = [
            NSSortDescriptor(key: "name", ascending: true, selector: #selector(NSString.localizedStandardCompare(_:)))
        ]
        return request
    }
}

extension Location: Identifiable {}
extension Item: Identifiable {}

protocol Photographed: NSManagedObject {
    var photo: Data? { get set }
    var thumbnail: Data? { get set }
}

extension Location: Photographed {}
extension Item: Photographed {}

extension Photographed {
    static func fetchWithoutPhotos() -> NSFetchRequest<Self> {
        let request = NSFetchRequest<Self>(entityName: String(describing: Self.self))
        request.sortDescriptors = []
        request.propertiesToFetch = entity().properties.filter { property in
            (property as? NSRelationshipDescription)?.isToMany != true
                && property.name != "photo" && property.name != "thumbnail"
        }.map(\.name)
        return request
    }

    func setPhoto(_ image: PhotoProcessing.Encoded?) {
        photo = image?.full
        thumbnail = image?.thumbnail
    }
}
