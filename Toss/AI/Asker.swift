import Foundation
import TossCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 「ポケットに聞く」。直近の項目の中身を文脈にして、端末内のモデルが短く答える。文字が流れ込む。
enum Asker {
    static var isAvailable: Bool {
#if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
#endif
        return false
    }

    static func context(from items: [Item]) -> String {
        items.prefix(6).map { item in
            var body = item.text ?? item.extractedText ?? ""
            if body.isEmpty, let u = item.understanding { body = u.summary ?? u.title }
            return "• \(item.title)\n\(String(body.prefix(700)))"
        }.joined(separator: "\n\n")
    }

    static func ask(_ question: String, items: [Item], onPartial: @escaping @MainActor (String) -> Void) async throws -> String {
#if canImport(FoundationModels)
        let session = LanguageModelSession(instructions: """
            You answer questions about the things in the person's pocket, using only the given items. \
            Reply in Japanese, in at most 3 sentences. Quote numbers and names exactly as they appear. \
            If the answer is not in the items, say 「ポケットの中には見当たりません」.
            """)
        let prompt = "ポケットの中身:\n\(context(from: items))\n\n質問: \(question)"
        var last = ""
        for try await partial in session.streamResponse(to: prompt) {
            last = partial.content
            await onPartial(last)
        }
        return last
#else
        throw CocoaError(.featureUnsupported)
#endif
    }
}
