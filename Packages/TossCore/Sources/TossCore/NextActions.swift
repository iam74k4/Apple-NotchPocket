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

    /// 期限を過ぎているか。時刻があれば今と比べ、日付だけなら今日より前か（list の「期限切れ」と同じ判定）。
    public func isOverdue(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let due else { return false }
        return timed ? due < now : due < calendar.startOfDay(for: now)
    }
}

public enum NextActions {
    /// 期限切れでも、これより古い物は「やること」に出さない（放っておいた物で埋まらないように）
    public static let staleAfter: TimeInterval = 14 * 24 * 3600

    /// 予定の場所として 2 行目に出す事実のラベル。予定に入れるときの場所にも使う。
    public static let placeLabels = ["場所", "会場", "住所", "Location", "Place"]

    static let moneyLabels = ["金額", "合計", "料金", "価格", "報酬", "謝礼", "代金", "費用", "総額", "支払", "請求"]

    /// 1 つの物の「やること」。片付けた物、読めていない物、行動の無い物は nil。
    public static func action(for item: Item, now: Date = Date()) -> NextAction? {
        guard item.doneAt == nil, let u = item.understanding else { return nil }
        let due = u.dueDate
        if let due, due < now.addingTimeInterval(-staleAfter) { return nil }
        let timed = u.dueIsTimed
        let isRequest = u.kind.hasPrefix("依頼")
        if isRequest, let draft = u.draft, !draft.isEmpty {
            // メールから来た依頼は、Mail で返信まで進める。ほかは下書きをコピー
            let primary = item.mail != nil ? Destinations.replyMail : Destinations.copyReply
            return NextAction(item: item, kind: .reply, due: due, timed: timed, primary: primary, amount: nil)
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

    /// 行の主ボタン（Enter と同じ）。やることならその行き先、訳があれば「訳をコピー」、ほかは固定の順の先頭。
    /// 片付けた物は期限を見ない（済んだ物にリマインダーを勧めない）。ピン留めと消すは主ボタンにしない。
    public static func primary(for item: Item, now: Date = Date()) -> Destination {
        if let action = action(for: item, now: now) { return action.primary }
        if item.translated != nil { return Destinations.translate }
        let split = Destinations.split(for: item.kind, suggested: item.understanding?.suggestedDestination,
                                       hasText: item.extractedText != nil,
                                       hasDue: item.doneAt == nil && item.understanding?.dueDate != nil)
        return (split.visible + split.more).first { $0 != Destinations.pin && $0 != Destinations.remove } ?? Destinations.copy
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

/// 行の 2 行目に出す「いちばん要る 1 行」。1 つの物に 1 つだけ。
/// 返事の下書き → 支払い → 予定 → 期限 → 訳 → 要約 → 事実 → 出どころ の順に、最初に当たった物。
public enum Glance: Equatable, Sendable {
    case draft(String)
    case pay(amount: String, due: Date, timed: Bool)
    case event(due: Date, timed: Bool, place: String?)
    case due(Date, timed: Bool)
    case translation(String)
    case summary(String)
    /// 読めた事実（ラベルと値）を 2 つまで。レシートの「合計 1,300 · 日付 10/16」など
    case facts([Fact])
    /// 出どころ（「PDF · 2.1 MB」、リンクのホスト名など）。文はアプリが作る
    case source

    public static func line(for item: Item, now: Date = Date()) -> Glance {
        if let action = NextActions.action(for: item, now: now) {
            switch action.kind {
            case .reply:
                if let draft = item.understanding?.draft, !draft.isEmpty { return .draft(draft) }
            case .pay:
                if let amount = action.amount, let due = action.due { return .pay(amount: amount, due: due, timed: action.timed) }
            case .event:
                if let due = action.due {
                    let place = item.understanding?.facts.first { f in NextActions.placeLabels.contains { f.label.contains($0) } }?.value
                    return .event(due: due, timed: action.timed, place: place)
                }
            case .due:
                if let due = action.due { return .due(due, timed: action.timed) }
            }
        }
        if let translated = item.translated, !translated.isEmpty { return .translation(translated) }
        if let summary = item.understanding?.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty { return .summary(summary) }
        let facts = (item.understanding?.facts ?? []).filter { !$0.value.trimmingCharacters(in: .whitespaces).isEmpty }
        if !facts.isEmpty { return .facts(Array(facts.prefix(2))) }
        return .source
    }
}
