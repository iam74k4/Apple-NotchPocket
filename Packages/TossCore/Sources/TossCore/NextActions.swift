import Foundation

/// 投げた物から取り出した「やること」。ポケットの主役。1 つの物から 1 つだけ。
/// 返事（依頼に下書きがある）、支払い（金額と期限）、予定（時刻のある日時）、期限（それ以外の日付）。
public struct NextAction: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case reply, pay, event, due
    }

    public let item: Item
    public let kind: Kind
    /// 期限や日時。返事で期限の無いものは nil
    public let due: Date?
    public let timed: Bool
    /// 主ボタンの行き先（返事をコピー、リマインダー、予定に入れる）
    public let primary: Destination
    /// 金額（支払いのとき）
    public let amount: String?

    public var id: UUID { item.id }
}

public enum NextActions {
    /// 期限切れでも、これより古い物は「やること」に出さない（放っておいた物で埋まらないように）
    public static let staleAfter: TimeInterval = 14 * 24 * 3600

    static let moneyLabels = ["金額", "合計", "料金", "価格", "報酬", "謝礼", "代金", "費用", "総額", "支払", "請求"]

    /// 1 つの物の「やること」。片付けた物、読めていない物、行動の無い物は nil。
    public static func action(for item: Item, now: Date = Date()) -> NextAction? {
        guard item.doneAt == nil, let u = item.understanding else { return nil }
        let due = u.dueDate
        if let due, due < now.addingTimeInterval(-staleAfter) { return nil }
        let timed = u.dueIsTimed
        let isRequest = u.kind.hasPrefix("依頼")
        if isRequest, let draft = u.draft, !draft.isEmpty {
            return NextAction(item: item, kind: .reply, due: due, timed: timed, primary: Destinations.copyReply, amount: nil)
        }
        guard let due else { return nil }
        let amount = u.facts.first { f in moneyLabels.contains { f.label.contains($0) } || f.value.contains("円") || f.value.contains("¥") || f.value.contains("$") }?.value
        // 過ぎた日付の金額（レシート）は、払い終わっているので行動ではない
        if let amount, due >= Calendar.current.startOfDay(for: now) {
            return NextAction(item: item, kind: .pay, due: due, timed: timed, primary: Destinations.reminder, amount: amount)
        }
        if amount != nil { return nil }
        if timed, !isRequest {
            return NextAction(item: item, kind: .event, due: due, timed: timed, primary: Destinations.calendar, amount: nil)
        }
        return NextAction(item: item, kind: .due, due: due, timed: timed, primary: Destinations.reminder, amount: nil)
    }

    /// 急ぐ順。期限切れ → 今日 → 返事を待たせている物（新しい順） → これからの期限（近い順）。
    public static func list(_ items: [Item], now: Date = Date(), calendar: Calendar = .current) -> [NextAction] {
        let actions = items.compactMap { action(for: $0, now: now) }
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        func bucket(_ a: NextAction) -> Int {
            guard let due = a.due else { return 2 }   // 期限の無い返事
            if a.timed ? due < now : due < calendar.startOfDay(for: now) { return 0 }
            if due < endOfToday { return 1 }
            return 3
        }
        return actions.sorted { a, b in
            let ba = bucket(a), bb = bucket(b)
            if ba != bb { return ba < bb }
            switch (a.due, b.due) {
            case let (x?, y?) where x != y: return x < y
            default: return a.item.createdAt > b.item.createdAt
            }
        }
    }
}
