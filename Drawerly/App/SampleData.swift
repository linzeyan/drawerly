#if DEBUG
    import CoreData
    import UIKit

    @MainActor
    enum SampleData {
        static var isRequested: Bool {
            UserDefaults.standard.bool(forKey: "DrawerlySampleData")
        }

        static func seed(_ inventory: Inventory) {
            let bedroom = inventory.addLocation(name: "主臥", parent: nil)
            let wardrobe = inventory.addLocation(name: "衣櫃", parent: bedroom)
            let drawer = inventory.addLocation(name: "左邊第二個抽屜", parent: wardrobe)
            let box = inventory.addLocation(name: "藍色收納盒", parent: drawer)
            wardrobe.note = "上層放換季衣物，下層是被子。"
            drawer.setPhoto(photo(.systemBrown, "archivebox"))
            add(inventory, "羊毛圍巾", in: wardrobe, quantity: 2, tags: "冬季")
            add(inventory, "護照", in: drawer, note: "全家四本，套著透明夾")
            add(inventory, "備用鑰匙", in: drawer)
            add(inventory, "三號電池", in: box, quantity: 12, tags: "備品, 電器", photo: (.systemOrange, "battery.100"))
            add(inventory, "四號電池", in: box, quantity: 6, tags: "備品, 電器")

            let kitchen = inventory.addLocation(name: "廚房", parent: nil)
            let sink = inventory.addLocation(name: "水槽下方櫃", parent: kitchen)
            let pantry = inventory.addLocation(name: "電器櫃上層", parent: kitchen)
            add(inventory, "保鮮膜", in: sink, quantity: 3)
            add(inventory, "垃圾袋（中）", in: sink, quantity: 1, threshold: 2, photo: (.systemGreen, "trash"))
            add(inventory, "咖啡豆", in: pantry, expiresAt: Calendar.current.date(byAdding: .day, value: 5, to: .now))

            let storage = inventory.addLocation(name: "儲藏室", parent: nil)
            let shelf = inventory.addLocation(name: "鐵架第三層", parent: storage)
            add(inventory, "聖誕燈", in: shelf, tags: "節慶")
            add(inventory, "露營燈", in: shelf, quantity: 2, tags: "露營, 電器")
            inventory.save()
        }

        /// A large household: 10 rooms, 310 locations and 2,000 items, 200 of them in the first
        /// drawer; two in five items and every drawer have a photo. docs/scripts/stress-ui.sh.
        /// `large`: the same places, 5,000 items that all have a photo, 2,000 of them in the first
        /// drawer. `drawers`: 1,000 drawers in 100 cabinets.
        enum StressSize: String {
            case usual, large, drawers
        }

        static func seedStress(_ inventory: Inventory, size: StressSize = .usual) {
            guard inventory.allLocations().isEmpty else { return }
            let context = inventory.context
            let photos = (0..<12).map(stressPhoto)
            var codes: Set<String> = []
            func location(_ name: String, in parent: Location?) -> Location {
                let location = Location(context: context)
                location.name = name
                location.parent = parent
                location.code = ShortCode.next(after: codes)
                codes.insert(location.code)
                return location
            }
            let split = size == .drawers ? 10 : 5
            var drawers: [Location] = []
            for room in 1...10 {
                let root = location("房間 \(room)", in: nil)
                for cabinet in 1...split {
                    let shelf = location("櫃子 \(room)-\(cabinet)", in: root)
                    for drawer in 1...split {
                        let box = location("抽屜 \(room)-\(cabinet)-\(drawer)", in: shelf)
                        box.setPhoto(photos[drawers.count % photos.count])
                        drawers.append(box)
                    }
                }
            }
            let nouns = ["一號電池", "羊毛圍巾", "充電線", "烏龍茶葉", "封箱膠帶", "蚊蟲藥膏", "摺疊雨傘", "舊相簿", "螺絲起子", "馬克杯"]
            let (total, together) = size == .large ? (5000, 2000) : (2000, 200)
            for index in 0..<total {
                let item = Item(context: context)
                item.name = "\(nouns[index % nouns.count]) \(String(format: "%04d", index))"
                item.location = index < together ? drawers[0] : drawers[1 + index % (drawers.count - 1)]
                item.quantity = Int64(index % 7 + 1)
                item.tags = index % 3 == 0 ? "備品, 電器" : ""
                item.note = index % 4 == 0 ? "去年整理時放進來的，用完記得補" : ""
                if index % 100 == 0 {
                    item.quantity = 1
                    item.lowStockThreshold = 2
                }
                if index % 100 == 5 {
                    item.expiresAt = Calendar.current.date(byAdding: .day, value: index / 20 - 20, to: .now)
                }
                if size == .large || index % 5 < 2 { item.setPhoto(photos[index % photos.count]) }
            }
            inventory.save()
        }

        /// Lets a UI test change the store while a list is on screen: it posts a Darwin notification,
        /// and the first item of the first drawer shows quantity 9030 or 7777 at the end.
        static func listenForStress() {
            for name in ["write", "photos"] {
                CFNotificationCenterAddObserver(
                    CFNotificationCenterGetDarwinNotifyCenter(), nil,
                    { _, _, name, _, _ in
                        let writes = (name?.rawValue as String?)?.hasSuffix("write") == true
                        Task { @MainActor in
                            if writes { await SampleData.writeInBackground() } else { await SampleData.addPhotos() }
                        }
                    }, "drawerly.stress.\(name)" as CFString, nil, .deliverImmediately)
            }
        }

        private static let photosDone: Int64 = 7777

        /// What an iCloud import does: 30 batches, half a second apart, each changing 100 items of
        /// the first drawer, adding five and deleting five.
        private static func writeInBackground() async {
            let context = Persistence.shared.container.newBackgroundContext()
            for round in 1...30 {
                await context.perform {
                    let request = NSFetchRequest<Item>(entityName: "Item")
                    request.predicate = NSPredicate(format: "location.name == %@", "抽屜 1-1-1")
                    request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
                    guard let items = try? context.fetch(request), let drawer = items.first?.location else { return }
                    for item in items.prefix(100) { item.quantity = Int64(9000 + round) }
                    for item in items.suffix(5) { context.delete(item) }
                    for index in 0..<5 {
                        let item = Item(context: context)
                        item.name = "同步 \(round)-\(index)"
                        item.location = drawer
                    }
                    try? context.save()
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }

        /// 200 photos, each through the steps of the item editor.
        private static func addPhotos() async {
            let inventory = Inventory(context: Persistence.shared.viewContext)
            let all = inventory.allLocations()
            guard let drawer = all.first(where: { $0.name == "抽屜 1-1-1" }) else { return }
            await addPhotos(200, to: drawer, inventory)
            let items = try? inventory.context.fetch(Item.fetchInOrder(inLocation: drawer.uuid ?? UUID()))
            items?.first?.quantity = photosDone
            inventory.save()
        }

        static func addPhotos(_ count: Int, to drawer: Location, _ inventory: Inventory) async {
            let camera = (0..<4).compactMap {
                stressImage($0, size: CGSize(width: 4032, height: 3024)).jpegData(compressionQuality: 0.9)
            }
            for index in 0..<count {
                guard let picked = UIImage(data: camera[index % camera.count]) else { return }
                let reduced = await PhotoProcessing.reduced(picked)
                let item = inventory.addItem(name: "新照片 \(index)", in: drawer)
                item.setPhoto(PhotoProcessing.encode(reduced))
                item.updatedAt = .now
                inventory.save()
            }
        }

        static func stressPhoto(_ seed: Int) -> PhotoProcessing.Encoded? {
            PhotoProcessing.encode(stressImage(seed, size: CGSize(width: 1600, height: 1200)))
        }

        static func stressImage(_ seed: Int, size: CGSize) -> UIImage {
            var state = UInt64(seed + 1)
            func random(_ limit: CGFloat) -> CGFloat {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(state >> 40) / CGFloat(1 << 24) * limit
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).image { context in
                for _ in 0..<6000 {
                    UIColor(hue: random(1), saturation: random(0.6), brightness: random(1), alpha: 0.8).setFill()
                    let side = 8 + random(size.width / 20)
                    context.cgContext.fillEllipse(
                        in: CGRect(x: random(size.width), y: random(size.height), width: side, height: side))
                }
            }
        }

        private static func add(
            _ inventory: Inventory, _ name: String, in location: Location, quantity: Int64 = 1, threshold: Int64 = 0,
            tags: String = "", note: String = "", expiresAt: Date? = nil, photo look: (UIColor, String)? = nil
        ) {
            let item = inventory.addItem(name: name, in: location)
            item.quantity = quantity
            item.lowStockThreshold = threshold
            item.tags = tags
            item.note = note
            item.expiresAt = expiresAt.map { Calendar.current.startOfDay(for: $0) }
            if let look { item.setPhoto(photo(look.0, look.1)) }
        }

        private static func photo(_ color: UIColor, _ symbol: String) -> PhotoProcessing.Encoded? {
            let size = CGSize(width: 1200, height: 900)
            let image = UIGraphicsImageRenderer(size: size).image { context in
                color.withAlphaComponent(0.35).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let configuration = UIImage.SymbolConfiguration(pointSize: 360, weight: .regular)
                if let glyph = UIImage(systemName: symbol, withConfiguration: configuration)?
                    .withTintColor(color, renderingMode: .alwaysOriginal)
                {
                    glyph.draw(
                        at: CGPoint(x: (size.width - glyph.size.width) / 2, y: (size.height - glyph.size.height) / 2))
                }
            }
            return PhotoProcessing.encode(image)
        }
    }
#endif
