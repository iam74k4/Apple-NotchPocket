import Foundation

/// 使い方の記録。端末の中だけ。仕様の「検証」の数字（1 日に投げた回数、行き先を押した割合、叩くの空振り）を自分で見るため。
enum Metrics {
    enum Key: String, CaseIterable {
        case throws_ = "throws", presses, asks, slamOpens, slamQuickClose = "slamQuick"
        var label: String {
            switch self {
            case .throws_: return String(localized: "投げた")
            case .presses: return String(localized: "行き先を押した")
            case .asks: return String(localized: "聞いた")
            case .slamOpens: return String(localized: "叩いて開いた")
            case .slamQuickClose: return String(localized: "叩いてすぐ閉じた")
            }
        }
    }

    private static let prefix = "metrics."

    static func day(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func bump(_ key: Key, by n: Int = 1) {
        var dict = UserDefaults.standard.dictionary(forKey: prefix + day()) as? [String: Int] ?? [:]
        dict[key.rawValue, default: 0] += n
        UserDefaults.standard.set(dict, forKey: prefix + day())
    }

    static func count(_ key: Key, on date: Date = Date()) -> Int {
        (UserDefaults.standard.dictionary(forKey: prefix + day(date)) as? [String: Int])?[key.rawValue] ?? 0
    }

    /// 直近 7 日の合計
    static func week(_ key: Key) -> Int {
        (0..<7).reduce(0) { sum, i in sum + count(key, on: Calendar.current.date(byAdding: .day, value: -i, to: Date())!) }
    }
}
