import Foundation
import UserNotifications

enum ReminderPlanner {
    struct ItemSnapshot {
        let id: UUID
        let locationID: UUID?
        let name: String
        let path: String
        let quantity: Int64
        let lowStockThreshold: Int64
        let expiresAt: Date?
    }

    struct Reminder: Equatable {
        enum Kind: Equatable { case expiresSoon, expiresToday, lowStock }
        let id: String
        let kind: Kind
        let itemName: String
        let path: String
        let locationID: UUID?
        let fireDate: Date?
    }

    static let idPrefix = "drawerly."
    static let maxPending = 60
    static let leadDays = 7
    static let hour = 9

    static func isLow(quantity: Int64, threshold: Int64) -> Bool {
        threshold > 0 && quantity <= threshold
    }

    static func lowStockID(_ item: ItemSnapshot) -> String {
        "\(idPrefix)low.\(item.id.uuidString).\(item.quantity)"
    }

    static func plan(
        _ items: [ItemSnapshot], now: Date, alreadyNotified: Set<String>, calendar: Calendar = .current
    ) -> [Reminder] {
        var scheduled: [Reminder] = []
        var immediate: [Reminder] = []
        for item in items {
            if isLow(quantity: item.quantity, threshold: item.lowStockThreshold) {
                let id = lowStockID(item)
                if !alreadyNotified.contains(id) {
                    immediate.append(
                        Reminder(
                            id: id, kind: .lowStock, itemName: item.name, path: item.path,
                            locationID: item.locationID, fireDate: nil))
                }
            }
            guard let expiresAt = item.expiresAt else { continue }
            let day = calendar.startOfDay(for: expiresAt)
            let candidates: [(Reminder.Kind, Date?)] = [
                (.expiresSoon, calendar.date(byAdding: .day, value: -leadDays, to: day)),
                (.expiresToday, day),
            ]
            for (kind, date) in candidates {
                guard let date, let fire = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: date),
                    fire > now
                else { continue }
                let suffix = kind == .expiresSoon ? "soon" : "today"
                scheduled.append(
                    Reminder(
                        id: "\(idPrefix)exp.\(suffix).\(item.id.uuidString).\(Int(day.timeIntervalSince1970))",
                        kind: kind, itemName: item.name, path: item.path, locationID: item.locationID,
                        fireDate: fire))
            }
        }
        scheduled.sort { ($0.fireDate ?? now) < ($1.fireDate ?? now) }
        return immediate + scheduled.prefix(max(0, maxPending - immediate.count))
    }
}

@MainActor
enum ReminderScheduler {
    private static let notifiedKey = "notifiedLowStock"

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func refresh(_ items: [ReminderPlanner.ItemSnapshot]) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }
        let defaults = UserDefaults.standard
        let notified = Set(defaults.stringArray(forKey: notifiedKey) ?? [])
        let reminders = ReminderPlanner.plan(items, now: .now, alreadyNotified: notified)

        let pending = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0.hasPrefix(ReminderPlanner.idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        for reminder in reminders {
            try? await center.add(request(for: reminder))
        }

        let currentLow = Set(
            items.filter { ReminderPlanner.isLow(quantity: $0.quantity, threshold: $0.lowStockThreshold) }
                .map(ReminderPlanner.lowStockID))
        let stillRelevant = notified.intersection(currentLow)
            .union(reminders.filter { $0.kind == .lowStock }.map(\.id))
        defaults.set(Array(stillRelevant), forKey: notifiedKey)
    }

    private static func request(for reminder: ReminderPlanner.Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        switch reminder.kind {
        case .expiresSoon:
            content.title = String(localized: "「\(reminder.itemName)」\(ReminderPlanner.leadDays) 天後到期")
        case .expiresToday:
            content.title = String(localized: "「\(reminder.itemName)」今天到期")
        case .lowStock:
            content.title = String(localized: "「\(reminder.itemName)」快用完了")
        }
        content.body = reminder.path
        content.sound = .default
        if let locationID = reminder.locationID {
            content.userInfo = ["url": DrawerlyLink.url(for: locationID).absoluteString]
        }
        let trigger: UNNotificationTrigger
        if let fireDate = reminder.fireDate {
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        } else {
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        }
        return UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger)
    }
}
