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

    /// 太字の記号と、答え全体を囲む括弧を外す。
    static func clean(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
        // 渡した文の見出し語を写したときは外す
        for label in ["便: ", "本文: ", "事実: ", "要点: ", "期限・日時: "] { t = t.replacingOccurrences(of: label, with: "") }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("「"), t.hasSuffix("」"), !t.dropFirst().contains("「") { t = String(t.dropFirst().dropLast()) }
        return t
    }

    static func ask(_ question: String, items: [Item], onPartial: @escaping @MainActor (String) -> Void) async throws -> String {
#if canImport(FoundationModels)
        let session = LanguageModelSession(instructions: """
            You answer questions about the things in the person's pocket, using only the given items. \
            The items are sorted so that the first one is most likely what the question is about. \
            Reply in Japanese (in English if the question is English), in at most 3 sentences, plain text without markdown. \
            Quote numbers, times and names exactly as they appear. Prefer the lines 金額 and 便 over the raw 本文. A receipt's total is 合計, never お釣り or お預かり. \
            If the answer is not in the items, say ポケットの中には見当たりません.
            """)
        let prompt = "ポケットの中身（関係が深い順）:\n\(AskContext.build(question: question, items: items))\n\n質問: \(question)"
        var last = ""
        for try await partial in session.streamResponse(to: prompt, options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 200)) {
            last = clean(partial.content)
            await onPartial(last)
        }
        return last
#else
        throw CocoaError(.featureUnsupported)
#endif
    }
}
