import Foundation
import TossCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 投げられた物を Apple Intelligence（端末内の Foundation Models）で読む。
/// 返すのは種類、20 文字の見出し、提案する行き先 1 つ、必要なときだけ 2 文の下書き。自由文は返させない。
/// 非対応機では makeIfAvailable が nil を返し、アプリは素のポケットとして動く。
struct FoundationModelsUnderstander: Understander {
#if canImport(FoundationModels)
    @Generable
    struct Reading {
        @Guide(description: "投げられた物の種類。request（返事が要る依頼）, info, document, image, memo, link のどれか") var kind: String
        @Guide(description: "20 文字以内の見出し。ファイルは中身の要点（金額、期日、相手、結論）を入れる") var title: String
        @Guide(description: "いちばん役に立つ行き先。copy, translate, airdrop, zip, jpeg, resize, reveal のどれか、または空") var destination: String
        @Guide(description: "入力が人からの依頼や質問のときだけ、こちらから相手に返す返事の下書きを 2 文以内で。入力の言い換えではなく返事。ファイル名だけの入力や説明の文なら空") var draft: String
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
            Be brief. Reply in Japanese. Never invent facts that are not in the input. \
            Write a draft only when the input is a message that asks the person for something. \
            The draft is the reply the person would send back to the sender, never a restatement of the input. \
            For a file name or a plain statement, leave draft empty.

            Example input: 田中です。来週の金曜に打ち合わせできますか？
            Example draft: 田中さん、来週の金曜で大丈夫です。時間はお任せします。
            Example input: 議事録.md（Markdown · 12 KB）
            Example draft: (empty)
            """)
        let response = try await session.respond(to: body, generating: Reading.self)
        let r = response.content
        let destination = Destinations.destination(id: r.destination)?.id
        let draft = r.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let kindLabel = Self.kindLabels[r.kind.lowercased()] ?? r.kind
        let allowDraft = (item.kind == .text || item.kind == .url) && Self.looksLikeReply(draft, to: body)
        return Understanding(kind: kindLabel, title: String(r.title.prefix(24)), suggestedDestination: destination,
                             draft: (allowDraft && !draft.isEmpty) ? draft : nil)
    }
#else
    static func makeIfAvailable() -> FoundationModelsUnderstander? { nil }
    func understand(_ item: Item) async throws -> Understanding? { nil }
#endif
}
