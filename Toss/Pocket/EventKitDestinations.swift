import EventKit
import Foundation
import TossCore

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
        return due.map { String(localized: "リマインダーに入れました · \(Self.short($0))") } ?? String(localized: "リマインダーに入れました")
    }

    /// 予定を入れる。時刻のない日付は終日。長さは文から読み（無ければ 1 時間）、場所があれば入れる。
    static func addEvent(title: String, notes: String?, start: Date, minutes: Int?, location: String?) async throws -> String {
        guard try await store.requestFullAccessToEvents() else { throw CocoaError(.userCancelled) }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.notes = notes
        event.location = location
        if Upcoming.hasTime(start) {
            event.startDate = start
            event.endDate = start.addingTimeInterval(TimeInterval((minutes ?? 60) * 60))
        } else {
            event.isAllDay = true
            event.startDate = Calendar.current.startOfDay(for: start)
            event.endDate = event.startDate
        }
        event.calendar = store.defaultCalendarForNewEvents
        try store.save(event, span: .thisEvent, commit: true)
        if event.isAllDay { return String(localized: "予定に入れました · \(Self.day(start)) 終日") }
        if let minutes { return String(localized: "予定に入れました · \(Self.short(start))（\(minutes) 分）") }
        return String(localized: "予定に入れました · \(Self.short(start))")
    }

    static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d"
        return f.string(from: date)
    }

    static func short(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "M/d HH:mm"
        return f.string(from: date)
    }
}
