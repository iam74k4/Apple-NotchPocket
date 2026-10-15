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
        @Guide(description: "投げられた物の種類。依頼、情報、書類、画像、メモ、リンクのどれか") var kind: String
        @Guide(description: "20 文字以内の見出し") var title: String
        @Guide(description: "いちばん役に立つ行き先。copy, translate, airdrop, zip, jpeg, resize, reveal のどれか、または空") var destination: String
        @Guide(description: "返事や要約が要るときだけ、2 文以内の下書き。要らなければ空") var draft: String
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
            body = "ファイル名: \(item.title)（\(item.subtitle)）"
        }
        let session = LanguageModelSession(instructions: """
            You read things a person dropped into a pocket on their Mac and help them act on it. \
            Be brief. Reply in Japanese. Never invent facts that are not in the input.
            """)
        let response = try await session.respond(to: body, generating: Reading.self)
        let r = response.content
        let destination = Destinations.destination(id: r.destination)?.id
        let draft = r.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return Understanding(kind: r.kind, title: String(r.title.prefix(24)), suggestedDestination: destination, draft: draft.isEmpty ? nil : draft)
    }
#else
    static func makeIfAvailable() -> FoundationModelsUnderstander? { nil }
    func understand(_ item: Item) async throws -> Understanding? { nil }
#endif
}
