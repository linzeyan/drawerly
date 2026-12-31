import CoreData
import SwiftUI

struct SearchResults: View {
    let query: String
    @Environment(Router.self) private var router
    @FetchRequest(fetchRequest: Item.fetchWithoutPhotos()) private var allItems: FetchedResults<Item>
    @FetchRequest(fetchRequest: Location.fetchWithoutPhotos()) private var allLocations: FetchedResults<Location>

    var body: some View {
        let items = Search.rank(allItems.map(SearchCandidates.item), query: query)
        let locations = Search.rank(allLocations.map(SearchCandidates.location), query: query)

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
                            let isDeleting = router.deleting.contains(location.objectID)
                            let label = VStack(alignment: .leading, spacing: 2) {
                                LocationRow(location: location, isDeleting: isDeleting)
                                if !location.ancestors.isEmpty {
                                    Text(location.ancestors.map(\.name).joined(separator: " › "))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if isDeleting {
                                label
                            } else {
                                Button {
                                    router.open(location)
                                } label: {
                                    label
                                }
                                .tint(.primary)
                            }
                        }
                    }
                }
            }
        }
    }
}
