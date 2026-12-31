import CoreData
import SwiftUI

struct LocationDetail: View {
    @ObservedObject var location: Location
    let items: FetchedResults<Item>
    @Environment(\.managedObjectContext) private var context
    @Environment(Router.self) private var router
    @Environment(\.persistence) private var persistence

    @State private var sheet: Sheet?
    @State private var confirmingDelete = false

    enum Sheet: Identifiable {
        case newLocation, newItem, edit, label, move, share
        case editItem(Item), moveItem(Item)

        var id: String {
            switch self {
            case .newLocation: "newLocation"
            case .newItem: "newItem"
            case .edit: "edit"
            case .label: "label"
            case .move: "move"
            case .share: "share"
            case .editItem(let item): "editItem-\(item.objectID)"
            case .moveItem(let item): "moveItem-\(item.objectID)"
            }
        }
    }

    private var inventory: Inventory { Inventory(context: context) }

    var body: some View {
        List {
            header
            let children = location.sortedChildren
            if !children.isEmpty {
                Section("裡面的位置") {
                    ForEach(children) { child in
                        if router.deleting.contains(child.objectID) {
                            LocationRow(location: child, isDeleting: true)
                        } else {
                            NavigationLink(value: child.uuid) {
                                LocationRow(location: child)
                            }
                        }
                    }
                }
            }
            if !items.isEmpty {
                Section("物品") {
                    ForEach(items) { item in
                        Button {
                            sheet = .editItem(item)
                        } label: {
                            ItemRow(item: item)
                        }
                        .tint(.primary)
                        .swipeActions {
                            Button("刪除", systemImage: "trash", role: .destructive) { inventory.delete(item) }
                            Button("移動", systemImage: "arrow.up.and.down.and.arrow.left.and.right") {
                                sheet = .moveItem(item)
                            }
                        }
                        .contextMenu {
                            Button("移動", systemImage: "arrow.up.and.down.and.arrow.left.and.right") {
                                sheet = .moveItem(item)
                            }
                            Button("刪除", systemImage: "trash", role: .destructive) { inventory.delete(item) }
                        }
                    }
                }
            }
        }
        .overlay {
            if (location.children ?? []).isEmpty && (location.items ?? []).isEmpty {
                ContentUnavailableView {
                    Label("這裡還是空的", systemImage: "tray")
                } description: {
                    Text("加入放在這裡的物品，或在裡面再分出抽屜、收納盒。")
                } actions: {
                    Button("新增物品") { sheet = .newItem }
                        .buttonStyle(.borderedProminent)
                    Button("新增裡面的位置") { sheet = .newLocation }
                }
                .padding(.top, 120)
            }
        }
        .navigationTitle(location.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu("新增", systemImage: "plus") {
                    Button("新增物品", systemImage: "shippingbox") { sheet = .newItem }
                    Button("新增裡面的位置", systemImage: "square.stack.3d.up") { sheet = .newLocation }
                }
                Menu("更多", systemImage: "ellipsis.circle") {
                    Button("顯示標籤", systemImage: "qrcode") { sheet = .label }
                    Button("編輯", systemImage: "pencil") { sheet = .edit }
                    Button("移動", systemImage: "arrow.up.and.down.and.arrow.left.and.right") { sheet = .move }
                    if location.parent == nil, persistence != nil {
                        Button("和家人共享", systemImage: "person.2") { sheet = .share }
                    }
                    Divider()
                    Button("刪除位置", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
        }
        .onAppear {
            #if DEBUG
                let defaults = UserDefaults.standard
                guard defaults.string(forKey: "DrawerlySampleOpen") == location.code else { return }
                switch defaults.string(forKey: "DrawerlySampleSheet") {
                case "label": sheet = .label
                case "newItem": sheet = .newItem
                case "move": sheet = .move
                default: break
                }
            #endif
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newLocation: LocationEditor(mode: .create(parent: location))
            case .newItem: ItemEditor(mode: .create(in: location))
            case .edit: LocationEditor(mode: .edit(location))
            case .label: LabelSheet(location: location)
            case .move: MovePicker(subject: .location(location))
            case .share:
                if let persistence { ShareSheet(location: location, persistence: persistence) }
            case .editItem(let item): ItemEditor(mode: .edit(item))
            case .moveItem(let item): MovePicker(subject: .item(item))
            }
        }
        .confirmationDialog(
            Text("刪除「\(location.name)」？"), isPresented: $confirmingDelete, titleVisibility: .visible
        ) {
            if hasContents && inventory.canMoveContentsUp(location) {
                Button(moveUpTitle) { delete(.moveContentsUp) }
            }
            Button(hasContents ? "連同裡面的東西一起刪除" : "刪除", role: .destructive) { delete(.deleteContents) }
        } message: {
            if hasContents && !inventory.canMoveContentsUp(location) {
                Text("這是最上層的位置，裡面的物品沒有地方可以移過去。要保留它們，請先移到別的位置。")
            }
        }
    }

    private var header: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                CodeChip(code: location.code, size: .header)
                if !location.ancestors.isEmpty {
                    Text(location.ancestors.map(\.name).joined(separator: " › "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !location.note.isEmpty {
                    Text(location.note)
                        .font(.body)
                }
                if let photo = location.photo {
                    PhotoBanner(data: photo)
                        .padding(.top, 4)
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        }
    }

    private var hasContents: Bool {
        !(location.children ?? []).isEmpty || !(location.items ?? []).isEmpty
    }

    private var moveUpTitle: String {
        if let parent = location.parent {
            return String(localized: "刪除，裡面的東西移到「\(parent.name)」")
        }
        return String(localized: "刪除，裡面的位置移到最上層")
    }

    private func delete(_ mode: LocationDeletion) {
        router.delete(location, mode, in: inventory)
    }
}
