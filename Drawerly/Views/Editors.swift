import CoreData
import SwiftUI

struct LocationEditor: View {
    enum Mode {
        case create(parent: Location?)
        case edit(Location)
    }

    let mode: Mode
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

    @State private var name = ""
    @State private var code = ""
    @State private var note = ""
    @State private var photo: UIImage?
    @State private var photoChanged = false
    @FocusState private var nameFocused: Bool

    private var inventory: Inventory { Inventory(context: context) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名稱", text: $name, prompt: Text(namePrompt))
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                Section {
                    TextField("編號", text: $code)
                        .monospaced()
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } header: {
                    Text("編號")
                } footer: {
                    if isDuplicateCode {
                        Label("已經有位置用了「\(code)」。標籤上的編號重複時，掃 QR 仍然會打開正確的位置。", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    } else {
                        Text("印在標籤上，沒帶手機時也對得上。")
                    }
                }
                Section("註解") {
                    TextField("註解", text: $note, prompt: Text("例如：冬季衣物、上層比較重"), axis: .vertical)
                        .lineLimit(2...6)
                }
                PhotoSection(
                    image: Binding(
                        get: { photo },
                        set: {
                            photo = $0
                            photoChanged = true
                        }))
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreating ? "新增" : "儲存", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var isCreating: Bool {
        if case .create = mode { return true }
        return false
    }

    private var title: String {
        switch mode {
        case .create(let parent?): String(localized: "新增到「\(parent.name)」")
        case .create(nil): String(localized: "新增位置")
        case .edit: String(localized: "編輯位置")
        }
    }

    private var namePrompt: String {
        switch mode {
        case .create(nil): String(localized: "例如：主臥、廚房、儲藏室")
        default: String(localized: "例如：衣櫃、左邊第二個抽屜、藍色收納盒")
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isDuplicateCode: Bool {
        let normalized = ShortCode.normalize(code)
        guard !normalized.isEmpty else { return false }
        let others = inventory.allLocations().filter {
            if case .edit(let location) = mode { return $0 != location }
            return true
        }
        return others.contains { ShortCode.normalize($0.code) == normalized }
    }

    private func load() {
        switch mode {
        case .create:
            code = ShortCode.next(after: inventory.allCodes())
            nameFocused = true
        case .edit(let location):
            name = location.name
            code = location.code
            note = location.note
            photo = location.photo.flatMap(UIImage.init(data:))
            photoChanged = false
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let normalizedCode = ShortCode.normalize(code)
        let location: Location
        switch mode {
        case .create(let parent):
            location = inventory.addLocation(name: trimmedName, parent: parent, code: normalizedCode)
            if parent == nil { router.open(location) }
        case .edit(let existing):
            location = existing
            location.name = trimmedName
            location.code = normalizedCode
        }
        location.note = note
        if photoChanged { location.setPhoto(photo.flatMap(PhotoProcessing.encode)) }
        location.updatedAt = .now
        inventory.save()
        dismiss()
    }
}

struct ItemEditor: View {
    enum Mode {
        case create(in: Location)
        case edit(Item)
    }

    let mode: Mode
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var quantity: Int64 = 1
    @State private var lowStockThreshold: Int64 = 0
    @State private var tags = ""
    @State private var note = ""
    @State private var hasExpiry = false
    @State private var expiresAt = Calendar.current.date(byAdding: .month, value: 6, to: .now) ?? .now
    @State private var photo: UIImage?
    @State private var photoChanged = false
    @FocusState private var nameFocused: Bool

    private var inventory: Inventory { Inventory(context: context) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名稱", text: $name, prompt: Text("例如：三號電池、護照、聖誕燈"))
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit(save)
                    Stepper(value: $quantity, in: 0...9999) {
                        LabeledContent("數量") {
                            Text("\(quantity)").monospacedDigit()
                        }
                    }
                }
                Section {
                    Stepper(value: $lowStockThreshold, in: 0...999) {
                        LabeledContent("剩幾個時提醒") {
                            if lowStockThreshold == 0 {
                                Text("關閉")
                            } else {
                                Text("\(lowStockThreshold)").monospacedDigit()
                            }
                        }
                    }
                    Toggle("到期日", isOn: $hasExpiry.animation())
                    if hasExpiry {
                        DatePicker("到期日", selection: $expiresAt, displayedComponents: .date)
                            .labelsHidden()
                    }
                } header: {
                    Text("提醒")
                } footer: {
                    Text("數量降到這個數字以下、或到期前 7 天與當天早上 9 點，會通知你。")
                }
                Section {
                    TextField("標籤", text: $tags, prompt: Text("例如：電器, 備品"))
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("標籤")
                } footer: {
                    Text("用逗號分開，搜尋時也會比對。")
                }
                Section("註解") {
                    TextField("註解", text: $note, prompt: Text("例如：盒子底下那包"), axis: .vertical)
                        .lineLimit(2...6)
                }
                PhotoSection(
                    image: Binding(
                        get: { photo },
                        set: {
                            photo = $0
                            photoChanged = true
                        }))
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isCreating ? "新增" : "儲存", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private var isCreating: Bool {
        if case .create = mode { return true }
        return false
    }

    private var title: String {
        switch mode {
        case .create(let location): String(localized: "新增到「\(location.name)」")
        case .edit: String(localized: "編輯物品")
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func load() {
        switch mode {
        case .create:
            nameFocused = true
        case .edit(let item):
            name = item.name
            quantity = item.quantity
            lowStockThreshold = item.lowStockThreshold
            tags = item.tags
            note = item.note
            if let date = item.expiresAt {
                hasExpiry = true
                expiresAt = date
            }
            photo = item.photo.flatMap(UIImage.init(data:))
            photoChanged = false
        }
    }

    private func save() {
        guard !trimmedName.isEmpty else { return }
        let item: Item
        switch mode {
        case .create(let location):
            item = inventory.addItem(name: trimmedName, in: location)
        case .edit(let existing):
            item = existing
            item.name = trimmedName
        }
        item.quantity = quantity
        item.lowStockThreshold = lowStockThreshold
        item.tags = Item.parseTags(tags).joined(separator: ", ")
        item.note = note
        item.expiresAt = hasExpiry ? Calendar.current.startOfDay(for: expiresAt) : nil
        if photoChanged { item.setPhoto(photo.flatMap(PhotoProcessing.encode)) }
        item.updatedAt = .now
        inventory.save()
        if lowStockThreshold > 0 || hasExpiry {
            Task { await ReminderScheduler.requestAuthorization() }
        }
        dismiss()
    }
}
