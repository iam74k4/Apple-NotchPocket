import Foundation

/// 日本語の日付表現を決定的に解く。「来週の火曜 15 時」「明日の 10 時」「10/24（金）まで」「月末」。
/// モデルは相対的な日付（来週、明日）を取り違えるので、文にそれがあればこちらが勝つ。見つからなければ nil。
public enum DateResolver {
    public struct Resolved: Equatable, Sendable {
        public var date: Date
        /// 文の中で日付と取った語（「来週の火曜」）。チップの表示に使える
        public var phrase: String
        /// 時刻まで書いてあったか（なければ 9:00 にしている）
        public var hasTime: Bool
    }

    /// 文に出てくる日（時刻なし、その日の 0 時）をすべて。モデルが出した日付が文にあるかを確かめるのに使う。
    public static func mentionedDays(in text: String, now: Date = Date(), calendar: Calendar = .current) -> [Date] {
        var cal = calendar
        cal.locale = Locale(identifier: "ja_JP")
        return candidates(in: normalize(text), now: now, cal: cal).map { cal.startOfDay(for: $0.day) }
    }

    /// その日が文に出てくるか。
    public static func isMentioned(_ date: Date, in text: String, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let day = calendar.startOfDay(for: date)
        return mentionedDays(in: text, now: now, calendar: calendar).contains { calendar.isDate($0, inSameDayAs: day) }
    }

    /// 文の中で最初に見つかった日付を、時刻付きで返す。
    public static func resolve(in text: String, now: Date = Date(), calendar: Calendar = .current) -> Resolved? {
        var cal = calendar
        cal.locale = Locale(identifier: "ja_JP")
        let s = normalize(text)
        let found = candidates(in: s, now: now, cal: cal)
        return choose(from: found, in: s, cal: cal)
    }

    typealias Candidate = (range: Range<String.Index>, day: Date, phrase: String)

    static func candidates(in s: String, now: Date, cal: Calendar) -> [Candidate] {
        let today = cal.startOfDay(for: now)
        var candidates: [Candidate] = []

        func add(_ r: Range<String.Index>, _ day: Date?) {
            guard let day else { return }
            candidates.append((r, day, String(s[r])))
        }

        // 1. 2026/10/24, 2026-10-24, 2026年10月24日
        for m in matches(#"(20\d{2})\s?[/\-年]\s?(\d{1,2})\s?[/\-月]\s?(\d{1,2})(?:\s?日)?"#, in: s) {
            guard let y = Int(s[m[1]]), let mo = Int(s[m[2]]), let d = Int(s[m[3]]) else { continue }
            add(m[0], exact(year: y, month: mo, day: d, cal: cal))
        }
        // 2. 10/24, 10月24日（年なし。30 日以上前なら来年）。「3日間」「10日分」は日付ではない
        for m in matches(#"(?<![\d/])(\d{1,2})\s?[/月]\s?(\d{1,2})(?:\s?日(?!間|分|後|前)|(?![\d日間分割週か月年時:/]))"#, in: s) {
            guard let mo = Int(s[m[1]]), let d = Int(s[m[2]]) else { continue }
            guard (1...12).contains(mo), (1...31).contains(d), !overlaps(m[0], candidates) else { continue }
            // 「1/2 カップ」「大さじ 1/2」のような分量は日付ではない
            if s[m[0]].contains("/") {
                let after = String(s[m[0].upperBound...].drop { $0 == " " }.prefix(8)).lowercased()
                let before = s[..<m[0].lowerBound].suffix(4)
                // 文は半角に寄せてあるので（カタカナも半角になる）、言葉も同じように寄せて比べる
                let units = ["カップ", "杯", "個", "本", "枚", "切れ", "量", "cup", "tsp", "tbsp", "inch", "in.", "lb", "oz", "の確率", "程度"].map(normalize)
                // 単位の言葉のあとに漢字や英字が続くなら、別の言葉の頭（「本番」「個人」「量産」「Ozawa」）なので単位ではない
                let isUnit: (String) -> Bool = { unit in
                    guard after.hasPrefix(unit) else { return false }
                    guard let next = after.dropFirst(unit.count).first else { return true }
                    let continues = next.isLetter && !(next.unicodeScalars.first.map { (0x3040...0x309F).contains($0.value) } ?? false)
                    return !continues
                }
                if units.contains(where: isUnit) || ["大さじ", "小さじ", "約"].contains(where: { before.hasSuffix($0) || before.hasSuffix($0 + " ") }) { continue }
            }
            let year = cal.component(.year, from: today)
            guard var day = exact(year: year, month: mo, day: d, cal: cal) else { continue }
            if day < cal.date(byAdding: .day, value: -30, to: today)! { day = cal.date(byAdding: .year, value: 1, to: day)! }
            add(m[0], day)
        }
        // 3. 今日、明日、明後日、来週の火曜、今週末、月末、来月末、3日後、2週間後
        let weekdayNames = ["日", "月", "火", "水", "木", "金", "土"]
        for m in matches(#"(今日|本日|明日|明後日|今週末|来週末|今月末|来月末|月末|(来週|再来週|今週)の?([日月火水木金土])曜日?|(?<![来今再])([日月火水木金土])曜日?|(\d{1,2})日後|(\d{1,2})週間後|来月(\d{1,2})日)"#, in: s) {
            guard !overlaps(m[0], candidates) else { continue }
            let word = String(s[m[0]])
            var day: Date?
            switch word {
            case "今日", "本日": day = today
            case "明日": day = cal.date(byAdding: .day, value: 1, to: today)
            case "明後日": day = cal.date(byAdding: .day, value: 2, to: today)
            case "今週末": day = next(weekday: 7, from: today, cal: cal, weeksAhead: 0, allowToday: true)
            case "来週末": day = next(weekday: 7, from: today, cal: cal, weeksAhead: 1, allowToday: false)
            case "月末", "今月末": day = endOfMonth(today, monthsAhead: 0, cal: cal)
            case "来月末": day = endOfMonth(today, monthsAhead: 1, cal: cal)
            default:
                if m[2].lowerBound != m[2].upperBound, let w = weekdayNames.firstIndex(of: String(s[m[3]])) {
                    let rel = String(s[m[2]])
                    let ahead = rel == "今週" ? 0 : (rel == "来週" ? 1 : 2)
                    day = next(weekday: w + 1, from: today, cal: cal, weeksAhead: ahead, allowToday: ahead == 0)
                } else if m[4].lowerBound != m[4].upperBound, let w = weekdayNames.firstIndex(of: String(s[m[4]])) {
                    // 「金曜まで」。今日より後の、次の金曜
                    day = next(weekday: w + 1, from: today, cal: cal, weeksAhead: nil, allowToday: false)
                } else if m[5].lowerBound != m[5].upperBound, let n = Int(s[m[5]]) {
                    day = cal.date(byAdding: .day, value: n, to: today)
                } else if m[6].lowerBound != m[6].upperBound, let n = Int(s[m[6]]) {
                    day = cal.date(byAdding: .day, value: n * 7, to: today)
                } else if m[7].lowerBound != m[7].upperBound, let d = Int(s[m[7]]) {
                    var c = cal.dateComponents([.year, .month], from: cal.date(byAdding: .month, value: 1, to: today)!)
                    c.day = d
                    day = cal.date(from: c)
                }
            }
            add(m[0], day)
        }
        // 4. 英語: October 20, Oct 20th, 20 Oct, today, tomorrow, next Friday, Friday, end of month
        let monthAlt = "jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"
        let monthIndex: (String) -> Int? = { name in
            let keys = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            return keys.firstIndex(of: String(name.lowercased().prefix(3))).map { $0 + 1 }
        }
        func monthDay(_ mo: Int, _ d: Int) -> Date? {
            guard (1...12).contains(mo), (1...31).contains(d) else { return nil }
            let year = cal.component(.year, from: today)
            guard var day = cal.date(from: DateComponents(year: year, month: mo, day: d)) else { return nil }
            if day < cal.date(byAdding: .day, value: -30, to: today)! { day = cal.date(byAdding: .year, value: 1, to: day)! }
            return day
        }
        for m in matches("(?i)\\b(\(monthAlt))\\.?\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b", in: s) where !overlaps(m[0], candidates) {
            if let mo = monthIndex(String(s[m[1]])), let d = Int(s[m[2]]) { add(m[0], monthDay(mo, d)) }
        }
        for m in matches("(?i)\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+(\(monthAlt))\\b", in: s) where !overlaps(m[0], candidates) {
            if let mo = monthIndex(String(s[m[2]])), let d = Int(s[m[1]]) { add(m[0], monthDay(mo, d)) }
        }
        let dayAlt = "sun|mon|tues?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?"
        let weekdayIndex: (String) -> Int? = { name in
            ["sun", "mon", "tue", "wed", "thu", "fri", "sat"].firstIndex(of: String(name.lowercased().prefix(3))).map { $0 + 1 }
        }
        for m in matches("(?i)\\b(today|tonight|tomorrow|end of (?:the )?month|(next|this)\\s+(\(dayAlt))day|(\(dayAlt))day)\\b", in: s) where !overlaps(m[0], candidates) {
            let word = String(s[m[1]]).lowercased()
            var day: Date?
            if word == "today" || word == "tonight" { day = today }
            else if word == "tomorrow" { day = cal.date(byAdding: .day, value: 1, to: today) }
            else if word.hasPrefix("end of") { day = endOfMonth(today, monthsAhead: 0, cal: cal) }
            else if m[2].lowerBound != m[2].upperBound, let w = weekdayIndex(String(s[m[3]])) {
                let ahead = String(s[m[2]]).lowercased() == "next" ? 1 : 0
                day = next(weekday: w, from: today, cal: cal, weeksAhead: ahead, allowToday: ahead == 0)
            } else if m[4].lowerBound != m[4].upperBound, let w = weekdayIndex(String(s[m[4]])) {
                day = next(weekday: w, from: today, cal: cal, weeksAhead: nil, allowToday: false)
            }
            add(m[0], day)
        }
        return candidates.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    static func choose(from ordered: [Candidate], in s: String, cal: Calendar) -> Resolved? {
        // 「まで」「締切」「期限」「納期」が直後に付く日付が期限。なければ最初に出た日付
        let markers = ["まで", "締切", "締め切り", "期限", "納期", "〆切"]
        let englishMarkers = ["by ", "due", "before ", "until ", "deadline", "no later than "]
        let deadline = ordered.first { c in
            let tail = s[c.range.upperBound...].prefix(10)
            let head = s[..<c.range.lowerBound].suffix(14).lowercased()
            return markers.contains { tail.contains($0) } || englishMarkers.contains { head.contains($0) }
        }
        guard let first = deadline ?? ordered.first else { return nil }

        // 時刻。日付の語のあと 24 文字以内にある「15時」「15:30」「午後3時」「10時半」。なければ 9:00
        let after = s[first.range.upperBound...].prefix(24)
        var hour = 9, minute = 0, hasTime = false
        // 英語の時刻（3:30pm、10 PM）を先に見る。午前・午後の付いた読みが、裸の「3:30」より正しい
        do {
            let str = String(after)
            if let t = matches(#"(?i)(?:at\s+)?\b(\d{1,2})(?::(\d{2}))?\s?(am|pm|a\.m\.|p\.m\.)"#, in: str).first, let h = Int(str[t[1]]), (1...12).contains(h) {
                let pm = str[t[3]].lowercased().hasPrefix("p")
                hour = pm ? (h % 12) + 12 : h % 12
                if t[2].lowerBound != t[2].upperBound, let mm = Int(str[t[2]]) { minute = mm }
                hasTime = true
            }
        }
        if !hasTime, let t = matches(#"(午前|午後|朝|昼|夕方|夜)?\s?(\d{1,2})\s?(?:時\s?(半|(\d{1,2})\s?分)?|:(\d{2}))"#, in: String(after)).first {
            let str = String(after)
            if let h = Int(str[t[2]]), (0...24).contains(h) {
                hour = h
                let prefix = t[1].lowerBound != t[1].upperBound ? String(str[t[1]]) : ""
                if ["午後", "夕方", "夜"].contains(prefix), h < 12 { hour += 12 }
                if prefix == "昼", h < 12, h != 12 { hour = h < 6 ? h + 12 : h }
                if t[3].lowerBound != t[3].upperBound, String(str[t[3]]) == "半" { minute = 30 }
                if t[4].lowerBound != t[4].upperBound, let mm = Int(str[t[4]]) { minute = mm }
                if t[5].lowerBound != t[5].upperBound, let mm = Int(str[t[5]]) { minute = mm }
                hasTime = true
            }
        }
        if !hasTime, String(after).lowercased().contains("noon") {
            hour = 12; hasTime = true
        }
        guard let date = cal.date(bySettingHour: min(hour, 23), minute: minute, second: 0, of: first.day) else { return nil }
        return Resolved(date: date, phrase: first.phrase, hasTime: hasTime)
    }

    // MARK: 部品

    /// その日が暦に本当にあるときだけ（2/30 を 3/2 に繰り越さない）。
    static func exact(year: Int, month: Int, day: Int, cal: Calendar) -> Date? {
        guard let date = cal.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return c.year == year && c.month == month && c.day == day ? date : nil
    }

    /// 全角の数字と記号を半角に。
    static func normalize(_ text: String) -> String {
        TextNormalizer.ascii(text)
    }

    static func overlaps(_ r: Range<String.Index>, _ list: [Candidate]) -> Bool {
        list.contains { $0.range.overlaps(r) }
    }

    /// 正規表現の全マッチを、グループの範囲の配列で返す（0 が全体。無いグループは空範囲）。
    static func matches(_ pattern: String, in s: String) -> [[Range<String.Index>]] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                if r.location == NSNotFound { return s.startIndex..<s.startIndex }
                return Range(r, in: s) ?? (s.startIndex..<s.startIndex)
            }
        }
    }

    /// weekday は Calendar の値（日=1 … 土=7）。weeksAhead が nil なら「次の X 曜」、0 なら今週、1 なら来週（月曜はじまり）。
    static func next(weekday: Int, from today: Date, cal: Calendar, weeksAhead: Int?, allowToday: Bool) -> Date? {
        let todayW = cal.component(.weekday, from: today)
        if let weeksAhead {
            // 月曜はじまりの週。日曜は週の最後
            func mondayIndex(_ w: Int) -> Int { (w + 5) % 7 }  // 月=0 … 日=6
            let delta = mondayIndex(weekday) - mondayIndex(todayW) + weeksAhead * 7
            if delta < 0 || (delta == 0 && !allowToday) { return cal.date(byAdding: .day, value: delta + 7, to: today) }
            return cal.date(byAdding: .day, value: delta, to: today)
        }
        var delta = (weekday - todayW + 7) % 7
        if delta == 0 && !allowToday { delta = 7 }
        return cal.date(byAdding: .day, value: delta, to: today)
    }

    static func endOfMonth(_ today: Date, monthsAhead: Int, cal: Calendar) -> Date? {
        guard let base = cal.date(byAdding: .month, value: monthsAhead, to: today),
              let range = cal.range(of: .day, in: .month, for: base) else { return nil }
        var c = cal.dateComponents([.year, .month], from: base)
        c.day = range.count
        return cal.date(from: c)
    }
}
