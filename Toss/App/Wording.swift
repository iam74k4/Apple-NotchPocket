import Foundation
import TossCore

/// 表示の言葉。保存された日本語（種類、行き先、事実のラベル）は、カタログ（Localizable.xcstrings）に訳があれば表示の言語に。
/// 無ければそのまま出す（モデルが書いた言葉など）。
enum Wording {
    static func local(_ japanese: String) -> String {
        Bundle.main.localizedString(forKey: japanese, value: japanese, table: nil)
    }

    /// 出どころ。「テキスト · 42 文字」「PDF · 2.3 MB」、リンクはホスト名
    static func subtitle(_ item: Item) -> String {
        switch item.kind {
        case .text:
            return String(localized: "テキスト · \((item.text ?? "").count) 文字")
        case .url:
            // ホスト名。見出しがホスト名のまま（読む前）なら、2 行目が同じにならないよう道筋まで出す
            guard let url = URL(string: item.text ?? item.title), let host = url.host() else { return "URL" }
            let path = url.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return (item.understanding?.title ?? item.title) == host && !path.isEmpty ? "\(host)/\(path)" : host
        case .file, .image:
            let ext = ((item.path ?? item.title) as NSString).pathExtension.uppercased()
            let name = ext.isEmpty ? (item.kind == .image ? String(localized: "画像") : String(localized: "ファイル")) : ext
            let size = item.byteCount.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return [name, size].compactMap { $0 }.joined(separator: " · ")
        }
    }

    static var isJapanese: Bool { (Bundle.main.preferredLocalizations.first ?? "ja").hasPrefix("ja") }

    /// 日付の言葉。今日・明日・明後日、それ以外は M/d。時刻があれば後ろに H:mm。
    static func day(_ date: Date, timed: Bool, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        let day: String
        switch days {
        case 0: day = String(localized: "今日")
        case 1: day = String(localized: "明日")
        // 「明後日」は日本語だけ。英語の "In 2 days 14:00" は読みにくいので日付にする
        case 2 where isJapanese: day = String(localized: "明後日")
        default: day = date.formatted(.dateTime.month(.defaultDigits).day())
        }
        guard timed else { return day }
        let t = calendar.dateComponents([.hour, .minute], from: date)
        return "\(day) \(t.hour ?? 0):\(String(format: "%02d", t.minute ?? 0))"
    }

    /// 行の 2 行目の文。区切り「 · 」でつなぐ部分の並び。warn の部分（期限切れの日付）だけをビューがオレンジにする。
    struct Segment: Equatable { var text: String; var warn = false }

    static func glance(_ glance: Glance, item: Item, overdue: Bool, now: Date = Date()) -> [Segment] {
        func when(_ date: Date, timed: Bool, until: Bool) -> Segment {
            let d = day(date, timed: timed, now: now)
            if overdue { return Segment(text: String(localized: "期限切れ · \(d)"), warn: true) }
            return Segment(text: until ? String(localized: "\(d) まで") : d)
        }
        switch glance {
        case .draft(let draft):
            // 行の中では改行を詰めて 1 つの文に（"Hi Mark,⏎⏎Sure…" が 3 行を食わないように）。コピーとメールでは元のまま
            let flat = draft.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
            return [Segment(text: String(localized: "「\(flat)」"))]
        case let .pay(amount, due, timed):
            return [Segment(text: amount), when(due, timed: timed, until: true)]
        case let .event(due, timed, place):
            return [when(due, timed: timed, until: false)] + (place.map { [Segment(text: $0)] } ?? [])
        case let .due(date, timed):
            return [when(date, timed: timed, until: true)]
        case .translation(let text):
            return [Segment(text: String(localized: "訳 · \(text)"))]
        case .summary(let text):
            return [Segment(text: text)]
        case .facts(let facts):
            return facts.map { Segment(text: "\(local($0.label)) \($0.value)") }
        case .source:
            return [Segment(text: subtitle(item))]
        }
    }
}
