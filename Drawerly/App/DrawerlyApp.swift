import CoreSpotlight
import SwiftUI

@main
struct DrawerlyApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var router: Router
    private let persistence: Persistence
    private let observer: StoreObserver?

    init() {
        let router = Router()
        _router = State(initialValue: router)
        #if DEBUG
            if SampleData.isRequested {
                persistence = Persistence(inMemory: true)
                let inventory = Inventory(context: persistence.viewContext)
                SampleData.seed(inventory)
                if let code = UserDefaults.standard.string(forKey: "DrawerlySampleOpen"),
                    let location = inventory.allLocations().first(where: { $0.code == code })
                {
                    router.open(location)
                }
                observer = nil
                return
            }
        #endif
        persistence = Persistence.shared
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "DrawerlyStressData") {
                let size = UserDefaults.standard.string(forKey: "DrawerlyStressSize") ?? ""
                SampleData.seedStress(
                    Inventory(context: persistence.viewContext), size: .init(rawValue: size) ?? .usual)
            }
            if UserDefaults.standard.bool(forKey: "DrawerlyStressListen") { SampleData.listenForStress() }
        #endif
        observer = StoreObserver(container: persistence.container)
        observer?.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistence.viewContext)
                .environment(\.persistence, persistence)
                .environment(router)
                .onOpenURL { url in
                    guard let id = DrawerlyLink.locationID(from: url) else { return }
                    router.open(id, in: Inventory(context: persistence.viewContext))
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                        let target = SpotlightIndexer.uuid(fromIdentifier: identifier)
                    else { return }
                    let inventory = Inventory(context: persistence.viewContext)
                    if target.isItem {
                        if let location = inventory.item(with: target.id)?.location { router.open(location) }
                    } else {
                        router.open(target.id, in: inventory)
                    }
                }
        }
    }
}
