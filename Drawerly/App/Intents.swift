import AppIntents
import CoreData

struct FindThingIntent: AppIntent {
    static let title: LocalizedStringResource = "找東西放在哪"
    static let description = IntentDescription("搜尋收哪裡記下的物品，告訴你它放在哪個位置。")

    @Parameter(title: "物品", requestValueDialog: IntentDialog("要找什麼？"))
    var query: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let inventory = Inventory(context: Persistence.shared.viewContext)
        let matches = Search.rank(inventory.allItems().map(SearchCandidates.item), query: query)
        guard let first = matches.first, let location = first.location else {
            return .result(dialog: IntentDialog("收哪裡沒有記錄「\(query)」。"))
        }
        let others = matches.count - 1
        if others > 0 {
            return .result(
                dialog: IntentDialog("「\(first.name)」在 \(location.pathText)（\(location.code)）。另外還有 \(others) 筆符合。"))
        }
        return .result(dialog: IntentDialog("「\(first.name)」在 \(location.pathText)（\(location.code)）。"))
    }
}

struct DrawerlyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: FindThingIntent(),
            phrases: [
                "用 \(.applicationName) 找東西",
                "在 \(.applicationName) 找東西放在哪",
            ],
            shortTitle: "找東西",
            systemImageName: "magnifyingglass")
    }
}
