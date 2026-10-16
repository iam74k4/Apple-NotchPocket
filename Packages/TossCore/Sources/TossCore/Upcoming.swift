import Foundation

/// 期限が近い物。ポケットの上に 3 つまで並べる。通知は出さない（開いたときに見える）。
public enum Upcoming {
    public struct Entry: Equatable, Sendable {
        public let item: Item
        public let due: Date
        /// 「今日 15:00」「明日」「期限切れ」（日本語。表示はアプリが言語に合わせて組み立てる）
        public let label: String
        public let overdue: Bool
        /// 今日から何日後か（期限切れは負）。時刻があれば「15:00」
        public let daysAhead: Int
        public let time: String?
    }

    /// 期限切れ（3 日以内）と、明後日までの物。期限の早い順に 3 つまで。
    public static func list(_ items: [Item], now: Date = Date(), calendar: Calendar = .current, limit: Int = 3) -> [Entry] {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: -3, to: today),
              let until = calendar.date(byAdding: .day, value: 3, to: today) else { return [] }
        return items.compactMap { item -> Entry? in
            guard let due = item.understanding?.dueDate, due >= from, due < until else { return nil }
            let timed = item.understanding?.dueHasTime ?? hasTime(due, calendar: calendar)
            let overdue = isOverdue(due, timed: timed, now: now, calendar: calendar)
            let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: due)).day ?? 0
            return Entry(item: item, due: due, label: label(for: due, timed: timed, now: now, calendar: calendar), overdue: overdue,
                         daysAhead: days, time: timed ? timeText(due, calendar: calendar) : nil)
        }
        .sorted { $0.due < $1.due }
        .prefix(limit)
        .map { $0 }
    }

    /// 時刻のない期限（0 時か 9 時ちょうど）は、その日の終わりまで期限切れにしない。
    public static func hasTime(_ date: Date, calendar: Calendar = .current) -> Bool {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return !(c.minute == 0 && (c.hour == 0 || c.hour == 9))
    }

    static func isOverdue(_ due: Date, timed: Bool? = nil, now: Date, calendar: Calendar) -> Bool {
        (timed ?? hasTime(due, calendar: calendar)) ? due < now : calendar.startOfDay(for: due) < calendar.startOfDay(for: now)
    }

    static func timeText(_ due: Date, calendar: Calendar) -> String? {
        let c = calendar.dateComponents([.hour, .minute], from: due)
        return "\(c.hour!):\(String(format: "%02d", c.minute!))"
    }

    public static func label(for due: Date, timed: Bool? = nil, now: Date = Date(), calendar: Calendar = .current) -> String {
        let timed = timed ?? hasTime(due, calendar: calendar)
        if isOverdue(due, timed: timed, now: now, calendar: calendar) { return "期限切れ" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        let day = days == 0 ? "今日" : days == 1 ? "明日" : days == 2 ? "明後日" : "\(calendar.component(.month, from: due))/\(calendar.component(.day, from: due))"
        guard timed, let time = timeText(due, calendar: calendar) else { return day }
        return "\(day) \(time)"
    }

}
