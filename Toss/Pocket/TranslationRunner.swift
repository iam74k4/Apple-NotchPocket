import NaturalLanguage
import SwiftUI
import Translation
import TossCore

/// 翻訳は端末内の Translation framework。日本語なら英語へ、それ以外は日本語へ。
/// SwiftUI の translationTask でしか呼べないので、ポケットの中に見えない部品として置く。
struct TranslationRunner: View {
    var model: PocketModel
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .translationTask(configuration) { @Sendable session in
                // session は Sendable ではないので、メインアクターに渡さずこの中だけで使う
                let item = await MainActor.run { model.translationRequest }
                guard let item else { return }
                let text = item.text ?? item.title
                do {
                    let response = try await session.translate(text)
                    let out = response.targetText
                    await MainActor.run { model.onTranslated?(item.id, out) }
                } catch {
                    await MainActor.run { model.toast = String(localized: "翻訳できませんでした。言語のデータが要るかもしれません") }
                }
                await MainActor.run { model.translationRequest = nil }
            }
            .onChange(of: model.translationRequest?.id) { _, id in
                guard id != nil, let item = model.translationRequest else { return }
                let text = item.text ?? item.title
                let detected = NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue ?? "ja"
                let source = Locale.Language(identifier: detected)
                let target = Locale.Language(identifier: detected == "ja" ? "en" : "ja")
                // 同じ設定だと再実行されないので、一度 nil にしてから入れ直す
                configuration = nil
                Task { @MainActor in configuration = .init(source: source, target: target) }
            }
    }
}
