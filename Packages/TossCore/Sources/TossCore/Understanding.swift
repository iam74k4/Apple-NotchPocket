import Foundation

/// モデルが投げられた物を読んだ結果。素の行き先には触らず、上に 1 行足すだけ。
public struct Understanding: Codable, Sendable, Equatable {
    /// 「依頼 · 返事が要る」「書類」「画像」など、短いラベル。
    public var kind: String
    /// 20 文字の見出し。
    public var title: String
    /// 先頭に出す行き先の id（Destinations の id）。なければ nil。
    public var suggestedDestination: String?
    /// 返事や要約の下書き。2 文まで。要らなければ nil。
    public var draft: String?

    public init(kind: String, title: String, suggestedDestination: String? = nil, draft: String? = nil) {
        self.kind = kind
        self.title = title
        self.suggestedDestination = suggestedDestination
        self.draft = draft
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
