import Foundation
import Testing

@testable import Drawerly

struct ReminderTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }()

    func date(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }

    func item(quantity: Int64 = 1, threshold: Int64 = 0, expires: Date? = nil) -> ReminderPlanner.ItemSnapshot {
        ReminderPlanner.ItemSnapshot(
            id: UUID(), locationID: UUID(), name: "咖啡豆", path: "廚房", quantity: quantity,
            lowStockThreshold: threshold, expiresAt: expires)
    }

    @Test func expiryGetsAWeekAheadAndSameDayMorningReminders() {
        let plan = ReminderPlanner.plan(
            [item(expires: date("2027-03-20 00:00"))], now: date("2027-03-01 12:00"), alreadyNotified: [],
            calendar: calendar)
        #expect(plan.map(\.kind) == [.expiresSoon, .expiresToday])
        #expect(plan.map(\.fireDate) == [date("2027-03-13 09:00"), date("2027-03-20 09:00")])
    }

    @Test func remindersInThePastAreDropped() {
        let plan = ReminderPlanner.plan(
            [item(expires: date("2027-03-20 00:00"))], now: date("2027-03-15 12:00"), alreadyNotified: [],
            calendar: calendar)
        #expect(plan.map(\.kind) == [.expiresToday])
    }

    @Test func lowStockNotifiesOncePerQuantity() {
        let low = item(quantity: 2, threshold: 2)
        let first = ReminderPlanner.plan([low], now: .now, alreadyNotified: [], calendar: calendar)
        #expect(first.map(\.kind) == [.lowStock])
        let again = ReminderPlanner.plan(
            [low], now: .now, alreadyNotified: Set(first.map(\.id)), calendar: calendar)
        #expect(again.isEmpty, "a family member's sync must not re-alert the same shortage")
    }

    @Test func zeroThresholdMeansOff() {
        #expect(!ReminderPlanner.isLow(quantity: 0, threshold: 0))
        #expect(ReminderPlanner.isLow(quantity: 0, threshold: 1))
    }

    @Test func pendingRemindersStayUnderTheSystemLimit() {
        let items = (0..<100).map { offset in
            item(expires: calendar.date(byAdding: .day, value: 10 + offset, to: date("2027-01-01 00:00")))
        }
        let plan = ReminderPlanner.plan(items, now: date("2027-01-01 00:00"), alreadyNotified: [], calendar: calendar)
        #expect(plan.count == ReminderPlanner.maxPending)
        #expect(plan.first?.fireDate == date("2027-01-04 09:00"), "the soonest reminders are the ones kept")
    }
}
