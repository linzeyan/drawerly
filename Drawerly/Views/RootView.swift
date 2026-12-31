import CoreData
import SwiftUI

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(\.managedObjectContext) private var context
    @Environment(\.persistence) private var persistence
    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(key: "code", ascending: true, selector: #selector(NSString.localizedStandardCompare(_:)))
        ],
        predicate: NSPredicate(format: "parent == nil")
    ) private var roots: FetchedResults<Location>

    @State private var query = ""
    @State private var addingLocation = false
    @State private var scanning = false
    @State private var printing = false

    var body: some View {
        @Bindable var router = router
        NavigationSplitView {
            sidebar
                .navigationTitle("收哪裡")
                .searchable(text: $query, prompt: Text("搜尋物品、位置或編號"))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("掃描標籤", systemImage: "qrcode.viewfinder") { scanning = true }
                    }
                    ToolbarItemGroup(placement: .primaryAction) {
                        if !roots.isEmpty {
                            Button("列印標籤", systemImage: "printer") { printing = true }
                        }
                        Button("新增位置", systemImage: "plus") { addingLocation = true }
                    }
                }
        } detail: {
            NavigationStack(path: $router.path) {
                Group {
                    if let root = router.root {
                        LocationScreen(id: root)
                    } else {
                        ContentUnavailableView(
                            "選一個位置", systemImage: "square.stack.3d.up", description: Text("或用上方的搜尋找東西放在哪。"))
                    }
                }
                .navigationDestination(for: UUID.self) { LocationScreen(id: $0) }
            }
        }
        .onAppear {
            #if DEBUG
                query = UserDefaults.standard.string(forKey: "DrawerlySampleQuery") ?? query
                printing = UserDefaults.standard.string(forKey: "DrawerlySampleSheet") == "print"
            #endif
        }
        .sheet(isPresented: $addingLocation) {
            LocationEditor(mode: .create(parent: nil))
        }
        .sheet(isPresented: $printing) {
            PrintLabelsView()
        }
        .sheet(isPresented: $scanning) {
            ScannerSheet { id in
                scanning = false
                router.open(id, in: Inventory(context: context))
            }
        }
        .alert("找不到這個位置", isPresented: $router.missingLink) {
            Button("好") {}
        } message: {
            Text("這張標籤的位置不在這台裝置的資料裡。如果是家人建立的，請先加入他們分享的資料。")
        }
        .alert("沒有刪掉這個位置", isPresented: $router.deletionFailed) {
            Button("好") {}
        } message: {
            Text("位置和裡面的東西都還在，請再試一次。")
        }
    }

    @ViewBuilder private var sidebar: some View {
        if !query.trimmingCharacters(in: .whitespaces).isEmpty {
            SearchResults(query: query)
        } else if roots.isEmpty {
            ContentUnavailableView {
                Label("還沒有任何位置", systemImage: "archivebox")
            } description: {
                Text("先加一個房間，例如「主臥」，再往裡面加櫃子和抽屜。")
            } actions: {
                Button("新增第一個位置") { addingLocation = true }
                    .buttonStyle(.borderedProminent)
            }
        } else {
            List(selection: rootSelection) {
                AttentionSection()
                Section {
                    ForEach(roots) { location in
                        let isDeleting = router.deleting.contains(location.objectID)
                        LocationRow(
                            location: location, isShared: persistence?.isShared(location) ?? false,
                            isDeleting: isDeleting
                        )
                        .tag(location.uuid ?? UUID())
                        .disabled(isDeleting)
                        .selectionDisabled(isDeleting)
                    }
                }
            }
        }
    }

    private var rootSelection: Binding<UUID?> {
        Binding(
            get: { router.root },
            set: {
                router.root = $0
                router.path = []
            })
    }
}

struct AttentionSection: View {
    @Environment(Router.self) private var router
    @FetchRequest private var items: FetchedResults<Item>

    init(now: Date = .now) {
        let soon = Calendar.current.date(byAdding: .day, value: ReminderPlanner.leadDays + 1, to: now) ?? now
        _items = FetchRequest(
            sortDescriptors: [NSSortDescriptor(key: "name", ascending: true)],
            predicate: NSPredicate(
                format: "(lowStockThreshold > 0 AND quantity <= lowStockThreshold) OR expiresAt < %@",
                Calendar.current.startOfDay(for: soon) as NSDate))
    }

    var body: some View {
        if !items.isEmpty {
            Section("需要注意") {
                ForEach(items) { item in
                    Button {
                        if let location = item.location { router.open(location) }
                    } label: {
                        ItemRow(item: item, showsPath: true)
                    }
                    .tint(.primary)
                }
            }
        }
    }
}

struct LocationScreen: View {
    @FetchRequest private var matches: FetchedResults<Location>
    @FetchRequest private var items: FetchedResults<Item>

    init(id: UUID) {
        _matches = FetchRequest(sortDescriptors: [], predicate: NSPredicate(format: "uuid == %@", id as CVarArg))
        _items = FetchRequest(fetchRequest: Item.fetchInOrder(inLocation: id))
    }

    var body: some View {
        if let location = matches.first {
            LocationDetail(location: location, items: items)
        } else {
            ContentUnavailableView("這個位置已經刪除", systemImage: "archivebox")
        }
    }
}
