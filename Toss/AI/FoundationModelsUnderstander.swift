import Foundation
import TossCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 投げられた物を Apple Intelligence（端末内の Foundation Models）で読む。
/// 返すのは種類、見出し、事実 3 つまで、1 文の要約、期限、提案する行き先 1 つ、依頼なら返事の下書き。自由文は返させない。
/// 非対応機では makeIfAvailable が nil を返し、アプリは素のポケットとして動く。
struct FoundationModelsUnderstander: Understander {
#if canImport(FoundationModels)
    @Generable
    struct FactReading {
        @Guide(description: "2〜3 文字のラベル。金額、期日、相手、件名、場所、数量 など") var label: String
        @Guide(description: "短い値。例: 1,284,000 円、11/30、田中さん") var value: String
    }

    @Generable
    struct Reading {
        @Guide(description: "投げられた物の種類。request（返事が要る依頼）, info, document, image, memo, link のどれか") var kind: String
        @Guide(description: "20 文字以内の見出し。中身の要点（何の、誰から、いくら、いつ）。ファイル名の繰り返しは不可") var title: String
        @Guide(description: "重要な事実を 3 つまで。入力にある数字と固有名詞だけ", .count(0...3)) var facts: [FactReading]
        @Guide(description: "文書なら中身の要約を 1 文。依頼やメモなら空") var summary: String
        @Guide(description: "期限や日時が入力にあれば ISO 8601 で（例 2026-11-30 または 2026-11-30T17:00）。なければ空") var dueDate: String
        @Guide(description: "いちばん役に立つ行き先。copy, translate, airdrop, zip, jpeg, resize, reveal, reminder, calendar, copyText のどれか、または空") var destination: String
        @Guide(description: "入力が人からの依頼や質問のときだけ、こちらから相手に返す返事の下書きを 2 文以内で。入力の言い換えではなく返事。ファイルや説明の文なら空") var draft: String
    }

    /// モデルが返す英語の種類を、カードに出す日本語のラベルに。
    static let kindLabels: [String: String] = [
        "request": "依頼 · 返事が要る", "info": "情報", "information": "情報", "document": "書類",
        "image": "画像", "memo": "メモ", "link": "リンク",
    ]

    /// 入力の言い換えや、問いのままの文は下書きとして出さない。
    static func looksLikeReply(_ draft: String, to input: String) -> Bool {
        guard !draft.isEmpty else { return false }
        if draft.hasSuffix("？") || draft.hasSuffix("?") || draft.hasSuffix("ますか。") { return false }
        let a = Set(draft.filter { !$0.isWhitespace && !$0.isPunctuation })
        let b = Set(input.filter { !$0.isWhitespace && !$0.isPunctuation })
        guard !a.isEmpty else { return false }
        let overlap = Double(a.intersection(b).count) / Double(a.count)
        return overlap < 0.8
    }

    static func parseDate(_ s: String) -> Date? {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy/MM/dd"] {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = .current
            f.dateFormat = format
            if let d = f.date(from: trimmed) { return format.contains("HH") ? d : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: d) }
        }
        return nil
    }

    static func makeIfAvailable() -> FoundationModelsUnderstander? {
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        return FoundationModelsUnderstander()
    }

    func understand(_ item: Item) async throws -> Understanding? {
        let body: String
        switch item.kind {
        case .text, .url:
            body = String((item.text ?? item.title).prefix(3000))
        case .file, .image:
            if let text = item.extractedText {
                body = "ファイル名: \(item.title)（\(item.subtitle)）\n--- 中身 ---\n" + String(text.prefix(2500))
            } else {
                body = "ファイル名: \(item.title)（\(item.subtitle)）"
            }
        }
        let session = LanguageModelSession(instructions: """
            You read things a person dropped into a pocket on their Mac and help them act on it. \
            The person is the RECIPIENT of any message in the input; the sender is someone else. \
            Be brief and concrete. Reply in Japanese. Never invent facts that are not in the input. \
            The title is a summary (who asks what, or what the document says) with the key number, person or date. \
            Never copy a sentence of the input into the title. \
            Write a draft only when the input is a message that asks the person for something. \
            The draft is what the RECIPIENT sends back to the sender: accept, decline, or ask one thing. \
            It must not repeat the request. For a file name or a plain statement, leave draft empty.

            Example input: 田中です。来週の金曜に打ち合わせできますか？
            Example title: 田中さんから、来週金曜の打ち合わせの打診
            Example facts: 相手 = 田中さん, 日時 = 来週の金曜
            Example draft: 田中さん、来週の金曜で大丈夫です。時間はお任せします。
            Example input: 鈴木です。見積の期限、10/24 まで延ばせますか？
            Example title: 鈴木さんから、見積の期限を 10/24 に延ばす相談
            Example draft: 鈴木さん、10/24 までで問題ありません。更新版をお待ちしています。
            Example input: ファイル名: 見積書.pdf  --- 中身 --- 合計金額 1,284,000 円 納期 2026 年 11 月 30 日
            Example title: 見積書 · 合計 1,284,000 円、納期 11/30
            Example facts: 金額 = 1,284,000 円, 納期 = 11/30
            Example dueDate: 2026-11-30
            Example draft: (empty)
            """)
        let response = try await session.respond(to: body, generating: Reading.self)
        let r = response.content
        let destination = Destinations.destination(id: r.destination)?.id
        let draft = r.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let kindLabel = Self.kindLabels[r.kind.lowercased()] ?? r.kind
        let allowDraft = (item.kind == .text || item.kind == .url) && Self.looksLikeReply(draft, to: body)
        let unknown: Set<String> = ["不明", "なし", "未定", "未記載", "記載なし", "n/a", "none", "unknown", "-", "—"]
        let facts = r.facts
            .filter { !$0.label.isEmpty && !$0.value.isEmpty && !unknown.contains($0.value.trimmingCharacters(in: .whitespaces).lowercased()) }
            .prefix(3)
            .map { Fact(label: String($0.label.prefix(4)), value: String($0.value.prefix(24))) }
        // 依頼の要約は言い換えになりがちなので出さない。文書でも入力の言い換えなら出さない
        var summary = r.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if r.kind.lowercased() == "request" || !Self.looksLikeReply(summary, to: body) { summary = "" }
        // 見出しがファイル名のままなら、事実から作る。依頼の見出しが問いのままなら、相手と事実から作る
        var title = r.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if r.kind.lowercased() == "request", title.hasSuffix("？") || title.hasSuffix("?") || title.contains("ますか") || title.contains("ください") {
            let who = facts.first { $0.label.contains("相手") || $0.label.contains("差出") }?.value
            let rest = facts.filter { !$0.label.contains("相手") && !$0.label.contains("差出") }.prefix(2).map { "\($0.label) \($0.value)" }
            let made = ([who.map { "\($0)から" }].compactMap { $0 } + rest).joined(separator: " · ")
            if !made.isEmpty { title = made }
        }
        let stem = (item.title as NSString).deletingPathExtension
        if (item.kind == .file || item.kind == .image), (title.isEmpty || title == stem || title == item.title), !facts.isEmpty {
            title = ([stem] + facts.prefix(2).map(\.value)).joined(separator: " · ")
        }
        return Understanding(kind: kindLabel, title: String(title.prefix(34)), suggestedDestination: destination,
                             draft: (allowDraft && !draft.isEmpty) ? draft : nil, facts: Array(facts),
                             summary: summary.isEmpty ? nil : String(summary.prefix(90)), dueDate: Self.parseDate(r.dueDate))
    }
#else
    static func makeIfAvailable() -> FoundationModelsUnderstander? { nil }
    func understand(_ item: Item) async throws -> Understanding? { nil }
#endif
}
