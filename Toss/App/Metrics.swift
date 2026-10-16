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
        // デモ（画面を撮る、見本で確かめる）は本物の使い方ではない。2 週間の判定を汚さない
        guard !DemoPocket.isOn else { return }
        var dict = UserDefaults.standard.dictionary(forKey: prefix + day()) as? [String: Int] ?? [:]
        dict[key.rawValue, default: 0] += n
        UserDefaults.standard.set(dict, forKey: prefix + day())
        prune()
    }

    /// 60 日より前の記録は消す（1 日 1 回だけ見る）
    static func prune(now: Date = Date()) {
        let today = day(now)
        guard UserDefaults.standard.string(forKey: prefix + "prunedOn") != today else { return }
        UserDefaults.standard.set(today, forKey: prefix + "prunedOn")
        guard let limit = Calendar.current.date(byAdding: .day, value: -60, to: now) else { return }
        let oldest = day(limit)
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix(prefix) && key != prefix + "prunedOn" {
            let date = String(key.dropFirst(prefix.count))
            if date.count == 10, date < oldest { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    /// 直近 n 日の合計
    static func total(_ key: Key, days: Int) -> Int {
        (0..<days).reduce(0) { sum, i in sum + count(key, on: Calendar.current.date(byAdding: .day, value: -i, to: Date())!) }
    }

    /// 記録が 1 つでもある日の数（直近 n 日）。使い始めて間もないときに平均が薄まらないように
    static func activeDays(_ days: Int) -> Int {
        (0..<days).filter { i in
            let date = Calendar.current.date(byAdding: .day, value: -i, to: Date())!
            return UserDefaults.standard.dictionary(forKey: prefix + day(date)) != nil
        }.count
    }

    /// 仕様の「検証」の線（ハブの決定）: 1 日に 5 回投げるか、投げた物の 3 割で行き先を押すか。直近 14 日で見る
    struct Verdict {
        var days: Int
        var throwsPerDay: Double
        var pressRate: Double
        var throwsOK: Bool { throwsPerDay >= 5 }
        var pressOK: Bool { pressRate >= 0.3 }
    }

    /// 1 日あたりは、直近 14 日のうち最初に使った日から今日までの日数で割る（使わなかった日も数える。使い始めたばかりでも薄まらない）
    static func verdict() -> Verdict {
        let span = (0..<14).last { i in
            UserDefaults.standard.dictionary(forKey: prefix + day(Calendar.current.date(byAdding: .day, value: -i, to: Date())!)) != nil
        }.map { $0 + 1 } ?? 1
        let t = total(.throws_, days: 14), p = total(.presses, days: 14)
        return Verdict(days: activeDays(14), throwsPerDay: Double(t) / Double(span), pressRate: t == 0 ? 0 : min(1, Double(p) / Double(t)))
    }

    static func count(_ key: Key, on date: Date = Date()) -> Int {
        (UserDefaults.standard.dictionary(forKey: prefix + day(date)) as? [String: Int])?[key.rawValue] ?? 0
    }

    /// 直近 7 日の合計
    static func week(_ key: Key) -> Int {
        (0..<7).reduce(0) { sum, i in sum + count(key, on: Calendar.current.date(byAdding: .day, value: -i, to: Date())!) }
    }
}
