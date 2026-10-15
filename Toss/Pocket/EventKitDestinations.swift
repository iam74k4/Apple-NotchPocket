import EventKit
import Foundation

/// リマインダーと予定。許可は初めて押したときに求める。
@MainActor
enum EventKitDestinations {
    private static let store = EKEventStore()

    static func addReminder(title: String, notes: String?, due: Date?) async throws -> String {
        guard try await store.requestFullAccessToReminders() else { throw CocoaError(.userCancelled) }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.notes = notes
        reminder.calendar = store.defaultCalendarForNewReminders()
        if let due {
            reminder.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
            reminder.addAlarm(EKAlarm(absoluteDate: due))
        }
        try store.save(reminder, commit: true)
        return due.map { "リマインダーに入れました · " + Self.short($0) } ?? "リマインダーに入れました"
    }

    static func addEvent(title: String, notes: String?, start: Date) async throws -> String {
        guard try await store.requestFullAccessToEvents() else { throw CocoaError(.userCancelled) }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.notes = notes
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        event.calendar = store.defaultCalendarForNewEvents
        try store.save(event, span: .thisEvent, commit: true)
        return "予定に入れました · " + Self.short(start)
    }

    static func short(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d HH:mm"
        return f.string(from: date)
    }
}
