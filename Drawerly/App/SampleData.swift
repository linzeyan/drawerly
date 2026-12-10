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
