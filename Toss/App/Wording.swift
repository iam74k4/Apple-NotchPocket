import Foundation
import TossCore

/// 表示の言葉。保存された日本語（種類、行き先、事実のラベル）は、カタログ（Localizable.xcstrings）に訳があれば表示の言語に。
/// 無ければそのまま出す（モデルが書いた言葉など）。
enum Wording {
    static func local(_ japanese: String) -> String {
        Bundle.main.localizedString(forKey: japanese, value: japanese, table: nil)
    }

    /// 行の下の補足。「テキスト · 42 文字」「PDF · 2.3 MB」
    static func subtitle(_ item: Item) -> String {
        switch item.kind {
        case .text:
            return String(localized: "テキスト · \((item.text ?? "").count) 文字")
        case .url:
            return "URL"
        case .file, .image:
            let ext = ((item.path ?? item.title) as NSString).pathExtension.uppercased()
            let name = ext.isEmpty ? (item.kind == .image ? String(localized: "画像") : String(localized: "ファイル")) : ext
            let size = item.byteCount.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return [name, size].compactMap { $0 }.joined(separator: " · ")
        }
    }

    /// 期限の帯の「今日 15:00」「明日」「期限切れ」
    static func upcoming(_ entry: Upcoming.Entry) -> String {
        if entry.overdue { return String(localized: "期限切れ") }
        let day: String
        switch entry.daysAhead {
        case 0: day = String(localized: "今日")
        case 1: day = String(localized: "明日")
        case 2: day = String(localized: "明後日")
        default: day = entry.due.formatted(.dateTime.month(.defaultDigits).day())
        }
        return entry.time.map { "\(day) \($0)" } ?? day
    }
}
