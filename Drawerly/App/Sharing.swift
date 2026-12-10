import CloudKit
import CoreData
import SwiftUI
import UIKit
import UserNotifications

extension EnvironmentValues {
    @Entry var persistence: Persistence? = nil
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let text = response.notification.request.content.userInfo["url"] as? String,
            let url = URL(string: text)
        else { return }
        await MainActor.run { UIApplication.shared.open(url) }
    }

    func application(
        _ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        let persistence = Persistence.shared
        guard let sharedStore = persistence.sharedStore else { return }
        persistence.container.acceptShareInvitations(from: [metadata], into: sharedStore) { _, error in
            if let error { print("Accepting the share failed: \(error)") }
        }
    }
}

struct ShareSheet: View {
    let location: Location
    let persistence: Persistence
    @Environment(\.dismiss) private var dismiss
    @State private var share: CKShare?
    @State private var failure: String?

    var body: some View {
        Group {
            if let share {
                CloudSharingView(share: share, container: CKContainer(identifier: Persistence.cloudContainerID))
                    .ignoresSafeArea()
            } else if let failure {
                ContentUnavailableView {
                    Label("無法共享", systemImage: "icloud.slash")
                } description: {
                    Text(failure)
                } actions: {
                    Button("好") { dismiss() }
                }
            } else {
                ProgressView("正在準備共享…")
            }
        }
        .task { await prepare() }
    }

    private func prepare() async {
        do {
            if let existing = try persistence.container.fetchShares(matching: [location.objectID])[location.objectID] {
                share = existing
                return
            }
            let (_, created, _) = try await persistence.container.share([location], to: nil)
            created[CKShare.SystemFieldKey.title] = location.name as CKRecordValue
            share = created
        } catch {
            failure = String(localized: "請確認這台裝置已登入 iCloud，並在「設定」中為收哪裡開啟 iCloud。")
        }
    }
}

private struct CloudSharingView: UIViewControllerRepresentable {
    let share: CKShare
    let container: CKContainer

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPrivate]
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}
}
