import CoreData
import SwiftUI

struct MovePicker: View {
    enum Subject {
        case location(Location)
        case item(Item)
    }

    let subject: Subject
    @Environment(\.managedObjectContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router
    @FetchRequest(
        sortDescriptors: [
            NSSortDescriptor(key: "code", ascending: true, selector: #selector(NSString.localizedStandardCompare(_:)))
        ],
        predicate: NSPredicate(format: "parent == nil")
    ) private var roots: FetchedResults<Location>

    private var inventory: Inventory { Inventory(context: context) }

    var body: some View {
        NavigationStack {
            List {
                if case .location(let location) = subject {
                    Section {
                        row(label: Text("最上層"), depth: 0, isCurrent: location.parent == nil) {
                            move(to: nil)
                        }
                    }
                }
                Section {
                    ForEach(flattened, id: \.location.objectID) { entry in
                        row(
                            label: Text(entry.location.name),
                            code: entry.location.code,
                            depth: entry.depth,
                            isCurrent: entry.location == currentParent,
                            isAllowed: isAllowed(entry.location)
                        ) {
                            move(to: entry.location)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private var title: String {
        switch subject {
        case .location(let location): String(localized: "把「\(location.name)」移到")
        case .item(let item): String(localized: "把「\(item.name)」移到")
        }
    }

    private var currentParent: Location? {
        switch subject {
        case .location(let location): location.parent
        case .item(let item): item.location
        }
    }

    private struct Entry {
        let location: Location
        let depth: Int
    }

    private var flattened: [Entry] {
        var result: [Entry] = []
        func visit(_ location: Location, depth: Int) {
            result.append(Entry(location: location, depth: depth))
            for child in location.sortedChildren { visit(child, depth: depth + 1) }
        }
        for root in roots { visit(root, depth: 0) }
        return result
    }

    private func isAllowed(_ destination: Location) -> Bool {
        switch subject {
        case .location(let location): inventory.canMove(location, to: destination)
        case .item(let item): inventory.canMove(item, to: destination)
        }
    }

    private func row(
        label: Text, code: String? = nil, depth: Int, isCurrent: Bool, isAllowed: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let code { CodeChip(code: code) }
                label.foregroundStyle(Color.primary)
                Spacer()
                if isCurrent {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel(Text("目前所在"))
                }
            }
            .opacity(isAllowed ? 1 : 0.35)
            .padding(.leading, CGFloat(depth) * 20)
            .contentShape(Rectangle())
        }
        .disabled(!isAllowed || isCurrent)
    }

    private func move(to destination: Location?) {
        switch subject {
        case .location(let location):
            inventory.move(location, to: destination)
            router.open(location)
        case .item(let item):
            guard let destination else { return }
            inventory.move(item, to: destination)
        }
        dismiss()
    }
}
