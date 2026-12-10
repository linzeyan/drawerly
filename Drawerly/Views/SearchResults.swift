import CoreData
import SwiftUI

struct SearchResults: View {
    let query: String
    @Environment(\.managedObjectContext) private var context
    @Environment(Router.self) private var router

    var body: some View {
        let inventory = Inventory(context: context)
        let items = Search.rank(inventory.allItems().map(SearchCandidates.item), query: query)
        let locations = Search.rank(inventory.allLocations().map(SearchCandidates.location), query: query)

        if items.isEmpty && locations.isEmpty {
            ContentUnavailableView.search(text: query)
        } else {
            List {
                if !items.isEmpty {
                    Section("物品") {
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
                if !locations.isEmpty {
                    Section("位置") {
                        ForEach(locations) { location in
                            Button {
                                router.open(location)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    LocationRow(location: location)
                                    if !location.ancestors.isEmpty {
                                        Text(location.ancestors.map(\.name).joined(separator: " › "))
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .tint(.primary)
                        }
                    }
                }
            }
        }
    }
}
