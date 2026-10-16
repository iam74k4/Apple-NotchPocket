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

    /// 質問が英語か（かなも漢字も無く、ラテン文字がある）。英語なら文脈の見出し語も答えも英語にする。
    public static func isEnglish(_ question: String) -> Bool {
        let scalars = question.unicodeScalars
        let cjk = scalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) || (0xFF66...0xFF9D).contains($0.value) }
        return !cjk && scalars.contains { ("a"..."z").contains($0) || ("A"..."Z").contains($0) }
    }

    /// モデルに渡す文。budget は文字数の上限。最初の物ほど本文を長く入れる。
    /// 見出し語（要点、事実、期限…）は質問の言語に合わせる。日本語の見出しのままだと、英語で聞いても日本語で答えてしまう。
    public static func build(question: String, items: [Item], budget: Int = 2200, maxItems: Int = 5) -> String {
        let english = isEnglish(question)
        var out: [String] = []
        var used = 0
        for (n, item) in rank(question: question, items: items).prefix(maxItems).enumerated() {
            let block = describe(item, bodyLimit: n == 0 ? 900 : 350, english: english)
            if used + block.count > budget, !out.isEmpty { break }
            out.append(block)
            used += block.count
        }
        return out.joined(separator: "\n\n")
    }

    /// 見出し語。日本語と英語
    struct Labels {
        let gist, facts, amount, due, leg, body: String
        static let ja = Labels(gist: "要点", facts: "事実", amount: "金額", due: "期限・日時", leg: "便", body: "本文")
        static let en = Labels(gist: "Gist", facts: "Facts", amount: "Amount", due: "Due", leg: "Leg", body: "Text")
    }

    static func describe(_ item: Item, bodyLimit: Int, english: Bool = false) -> String {
        let l = english ? Labels.en : Labels.ja
        var lines: [String] = []
        let kind = english ? kindName(item.kind, english: true) : (item.understanding?.kind ?? kindName(item.kind))
        lines.append("■ [\(kind)] \(item.title)")
        if let u = item.understanding, u.title != item.title { lines.append("\(l.gist): \(u.title)") }
        if let facts = item.understanding?.facts, !facts.isEmpty {
            lines.append("\(l.facts): " + facts.map { "\($0.label) \($0.value)" }.joined(separator: english ? "; " : "、"))
        }
        let body = item.text ?? item.extractedText ?? ""
        if let amount = AmountResolver.resolve(in: body) {
            lines.append(english ? "\(l.amount) (\(amount.label)): \(amount.value)" : "\(l.amount)（\(amount.label)）: \(amount.value)")
        }
        if let due = item.understanding?.dueDate {
            let f = DateFormatter()
            f.locale = Locale(identifier: english ? "en_US_POSIX" : "ja_JP")
            f.dateFormat = english ? "EEE, MMM d, yyyy H:mm" : "yyyy/M/d（EEE）H:mm"
            lines.append("\(l.due): \(f.string(from: due))")
        }
        lines += legs(in: body, english: english).prefix(4).map { "\(l.leg): \($0)" }
        if !body.isEmpty { lines.append("\(l.body): " + String(body.prefix(bodyLimit))) }
        return lines.joined(separator: "\n")
    }

    /// 「羽田 08:10 → 福岡 10:05」を「羽田 08:10 発、福岡 10:05 着」に。矢印は読み違えやすい。
    static func legs(in body: String, english: Bool = false) -> [String] {
        let pattern = #"(\S+)\s+(\d{1,2}:\d{2})\s*(?:→|->|ー>|〜|～)\s*(\S+)\s+(\d{1,2}:\d{2})"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = body as NSString
        return re.matches(in: body, range: NSRange(location: 0, length: ns.length)).map { m in
            let from = ns.substring(with: m.range(at: 1)), dep = ns.substring(with: m.range(at: 2))
            let to = ns.substring(with: m.range(at: 3)), arr = ns.substring(with: m.range(at: 4))
            if english { return "to \(to): departs \(from) at \(dep), arrives \(to) at \(arr)" }
            return "\(to)行き: \(from)を \(dep) に出発、\(to)に \(arr) に到着"
        }
    }

    static func kindName(_ kind: ItemKind, english: Bool = false) -> String {
        if english {
            switch kind {
            case .text: return "text"
            case .url: return "link"
            case .file: return "file"
            case .image: return "image"
            }
        }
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
