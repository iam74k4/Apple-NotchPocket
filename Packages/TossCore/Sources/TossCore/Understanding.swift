import Foundation

/// 取り出した事実。「金額: 1,284,000 円」「期日: 11/30」のように、ラベルと値。
public struct Fact: Codable, Sendable, Equatable {
    public var label: String
    public var value: String
    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

/// モデルが投げられた物を読んだ結果。素の行き先には触らず、見出しと事実と提案を足す。
public struct Understanding: Codable, Sendable, Equatable {
    /// 「依頼 · 返事が要る」「書類」「画像」など、短いラベル。
    public var kind: String
    /// 20 文字の見出し。中身の要点。
    public var title: String
    /// 先頭に出す行き先の id（Destinations の id）。なければ nil。
    public var suggestedDestination: String?
    /// 返事や要約の下書き。2 文まで。要らなければ nil。
    public var draft: String?
    /// 重要な事実。3 つまで。
    public var facts: [Fact]
    /// 文書の 1 文の要約。
    public var summary: String?
    /// 期限や日時。リマインダーと予定に使う。
    public var dueDate: Date?
    /// 期限に時刻まで書いてあったか（9:00 ちょうどの会議を終日にしないため）。古い保存では nil で、そのときは時刻から推し量る。
    public var dueHasTime: Bool?

    public init(kind: String, title: String, suggestedDestination: String? = nil, draft: String? = nil,
                facts: [Fact] = [], summary: String? = nil, dueDate: Date? = nil) {
        self.kind = kind
        self.title = title
        self.suggestedDestination = suggestedDestination
        self.draft = draft
        self.facts = facts
        self.summary = summary
        self.dueDate = dueDate
    }

    enum CodingKeys: String, CodingKey { case kind, title, suggestedDestination, draft, facts, summary, dueDate, dueHasTime }

    /// 古い保存（facts などがない）も読めるように。
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(String.self, forKey: .kind)
        title = try c.decode(String.self, forKey: .title)
        suggestedDestination = try c.decodeIfPresent(String.self, forKey: .suggestedDestination)
        draft = try c.decodeIfPresent(String.self, forKey: .draft)
        facts = try c.decodeIfPresent([Fact].self, forKey: .facts) ?? []
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        dueDate = try c.decodeIfPresent(Date.self, forKey: .dueDate)
        dueHasTime = try c.decodeIfPresent(Bool.self, forKey: .dueHasTime)
    }

    /// 期限に時刻があるか。記録があればそれ、なければ 0 時と 9 時ちょうど以外を時刻ありとみなす。
    public var dueIsTimed: Bool {
        guard let due = dueDate else { return false }
        return dueHasTime ?? Upcoming.hasTime(due)
    }
}

/// 読む人。アプリ側で Foundation Models を使う実装を差し込む。非対応機とテストは NoUnderstander。
public protocol Understander: Sendable {
    func understand(_ item: Item) async throws -> Understanding?
}

public struct NoUnderstander: Understander {
    public init() {}
    public func understand(_ item: Item) async throws -> Understanding? { nil }
}
