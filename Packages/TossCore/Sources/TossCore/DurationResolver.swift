import Foundation

/// 予定の長さを文から読む。「30 分ほど」「1 時間」「1 時間半」「13:00〜17:00」「15 時から 16 時半」「for 45 minutes」。
/// 読めなければ nil（呼ぶ側は 1 時間にする）。
public enum DurationResolver {
    public static func minutes(in text: String) -> Int? {
        let s = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        // 1. 時刻の範囲: 13:00〜17:00、13:00-17:00、15 時から 16 時半
        if let m = first(#"(\d{1,2})(?::(\d{2})|\s?時(半)?)\s*(?:〜|~|～|-|–|から|to)\s*(\d{1,2})(?::(\d{2})|\s?時(半)?)"#, in: s) {
            let h1 = Int(m[1]) ?? 0, m1 = Int(m[2]) ?? (m[3].isEmpty ? 0 : 30)
            let h2 = Int(m[4]) ?? 0, m2 = Int(m[5]) ?? (m[6].isEmpty ? 0 : 30)
            let d = (h2 * 60 + m2) - (h1 * 60 + m1)
            if d > 0 && d <= 12 * 60 { return d }
        }
        // 2. 長さ: 1 時間半、2 時間、30 分、1.5 時間
        // 「2 時間前」「10 分後」は長さではない
        func notRelative(_ match: String) -> Bool {
            guard let r = s.range(of: match) else { return true }
            let next = s[r.upperBound...].drop { $0 == " " }
            return !(next.hasPrefix("前") || next.hasPrefix("後"))
        }
        if let m = first(#"(\d+(?:\.\d+)?)\s?時間(半)?"#, in: s), let h = Double(m[1]), notRelative(m[0]) {
            return Int(h * 60) + (m[2].isEmpty ? 0 : 30)
        }
        // 「10時15分」の 15 分は時刻の一部で、長さではない
        if let m = first(#"(?<![時:\d])(?<!時 )(\d{1,3})\s?分(?:間|ほど|程度|くらい|ぐらい)?"#, in: s), let n = Int(m[1]), (5...600).contains(n), notRelative(m[0]) {
            return n
        }
        // 3. 英語: for 45 minutes, for an hour, 2 hours
        let lower = s.lowercased()
        if lower.contains("half an hour") || lower.contains("half hour") { return 30 }
        if lower.contains("an hour and a half") || lower.contains("hour and a half") { return 90 }
        if lower.contains("an hour") || lower.contains("one hour") { return 60 }
        if let m = first(#"(\d+(?:\.\d+)?)\s?(hours?|hrs?)"#, in: lower), let h = Double(m[1]) { return Int(h * 60) }
        if let m = first(#"(\d{1,3})\s?(minutes?|mins?)"#, in: lower), let n = Int(m[1]) { return n }
        return nil
    }

    /// 最初のマッチの各グループ（無いグループは空文字）。
    static func first(_ pattern: String, in s: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : (s as NSString).substring(with: r)
        }
    }
}
