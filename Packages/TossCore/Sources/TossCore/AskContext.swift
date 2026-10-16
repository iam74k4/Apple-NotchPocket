import Foundation

/// 「ポケットに聞く」でモデルに渡す文脈。質問に関係する物を選び、事実と期限と、規則で読んだ金額を添える。
/// 端末内のモデルは文脈が短い（約 4,000 トークン）ので、直近から順に詰めるのではなく、効く物だけを渡す。
public enum AskContext {
    /// 質問に関係する順に並べた項目（関係が見つからなければ新しい順）。
    public static func rank(question: String, items: [Item]) -> [Item] {
        let q = keyBigrams(question)
        let scored = items.enumerated().map { (index, item) in (item, score(q, item), index) }
        return scored.sorted { a, b in a.1 != b.1 ? a.1 > b.1 : a.2 < b.2 }.map(\.0)
    }

    /// モデルに渡す文。budget は文字数の上限。最初の物ほど本文を長く入れる。
    public static func build(question: String, items: [Item], budget: Int = 2200, maxItems: Int = 5) -> String {
        var out: [String] = []
        var used = 0
        for (n, item) in rank(question: question, items: items).prefix(maxItems).enumerated() {
            let block = describe(item, bodyLimit: n == 0 ? 900 : 350)
            if used + block.count > budget, !out.isEmpty { break }
            out.append(block)
            used += block.count
        }
        return out.joined(separator: "\n\n")
    }

    static func describe(_ item: Item, bodyLimit: Int) -> String {
        var lines: [String] = []
        let kind = item.understanding?.kind ?? kindName(item.kind)
        lines.append("■ [\(kind)] \(item.title)")
        if let u = item.understanding, u.title != item.title { lines.append("要点: \(u.title)") }
        if let facts = item.understanding?.facts, !facts.isEmpty {
            lines.append("事実: " + facts.map { "\($0.label) \($0.value)" }.joined(separator: "、"))
        }
        let body = item.text ?? item.extractedText ?? ""
        if let amount = AmountResolver.resolve(in: body) { lines.append("金額（\(amount.label)）: \(amount.value)") }
        if let due = item.understanding?.dueDate {
            let f = DateFormatter()
            f.locale = Locale(identifier: "ja_JP")
            f.dateFormat = "yyyy/M/d（EEE）H:mm"
            lines.append("期限・日時: \(f.string(from: due))")
        }
        lines += legs(in: body).prefix(4).map { "便: \($0)" }
        if !body.isEmpty { lines.append("本文: " + String(body.prefix(bodyLimit))) }
        return lines.joined(separator: "\n")
    }

    /// 「羽田 08:10 → 福岡 10:05」を「羽田 08:10 発、福岡 10:05 着」に。矢印は読み違えやすい。
    static func legs(in body: String) -> [String] {
        let pattern = #"(\S+)\s+(\d{1,2}:\d{2})\s*(?:→|->|ー>|〜|～)\s*(\S+)\s+(\d{1,2}:\d{2})"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = body as NSString
        return re.matches(in: body, range: NSRange(location: 0, length: ns.length)).map { m in
            let from = ns.substring(with: m.range(at: 1)), dep = ns.substring(with: m.range(at: 2))
            let to = ns.substring(with: m.range(at: 3)), arr = ns.substring(with: m.range(at: 4))
            return "\(to)行き: \(from)を \(dep) に出発、\(to)に \(arr) に到着"
        }
    }

    static func kindName(_ kind: ItemKind) -> String {
        switch kind {
        case .text: return "文"
        case .url: return "リンク"
        case .file: return "ファイル"
        case .image: return "画像"
        }
    }

    /// 項目の手がかりの文字。中身から分かる呼び名（レシート、飛行機）も足す。
    static func searchable(_ item: Item) -> String {
        var parts = [item.title, item.text ?? "", item.extractedText ?? ""]
        if let u = item.understanding { parts += [u.title, u.kind, u.summary ?? ""] + u.facts.map { "\($0.label) \($0.value)" } }
        let body = (item.text ?? "") + (item.extractedText ?? "")
        if body.contains("合計") && ["お釣", "おつり", "お預", "小計"].contains(where: { body.contains($0) }) { parts.append("レシート 領収書 買い物 支払い") }
        if ["ANA", "JAL", "便", "→"].contains(where: { body.contains($0) }) && body.range(of: #"\d{1,2}:\d{2}"#, options: .regularExpression) != nil {
            parts.append("飛行機 フライト 便 出発 到着 旅程")
        }
        if item.kind == .image { parts.append("画像 写真") }
        return parts.joined(separator: " ")
    }

    static func score(_ question: Set<String>, _ item: Item) -> Int {
        guard !question.isEmpty else { return 0 }
        let text = searchable(item)
        let lower = text.lowercased()
        return question.reduce(0) { $0 + (lower.contains($1) ? 1 : 0) }
    }

    /// 質問の手がかりになる 2 文字の並び。ひらがなだけの並び（「はい」「です」）と記号は除く。英単語はそのまま。
    static func keyBigrams(_ s: String) -> Set<String> {
        let chars = Array(s.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation && !"？?！!、。「」".contains($0) })
        var out = Set<String>()
        if chars.count >= 2 {
            for i in 0..<(chars.count - 1) {
                let pair = String(chars[i]) + String(chars[i + 1])
                if pair.unicodeScalars.allSatisfy({ (0x3040...0x309F).contains($0.value) }) { continue }
                if pair.allSatisfy({ $0.isASCII }) { continue }
                out.insert(pair)
            }
        }
        for word in s.lowercased().split(whereSeparator: { !$0.isASCII || !($0.isLetter || $0.isNumber) }) where word.count >= 3 {
            out.insert(String(word))
        }
        return out
    }
}
