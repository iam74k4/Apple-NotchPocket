import Foundation
import TossCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 投げられた物を Apple Intelligence（端末内の Foundation Models）で読む。
/// 返すのは種類、見出し、事実 3 つまで、1 文の要約、期限、提案する行き先 1 つ、依頼なら返事の下書き。自由文は返させない。
/// 非対応機では makeIfAvailable が nil を返し、アプリは素のポケットとして動く。
struct FoundationModelsUnderstander: Understander {
    /// 見出し、事実、要約を書く言葉。表示の言語に合わせる（返事の下書きは、届いた文の言葉）。
    enum Language: Sendable { case japanese, english
        static var current: Language { (Bundle.main.preferredLocalizations.first ?? "ja").hasPrefix("ja") ? .japanese : .english }
    }
    var language: Language = .current

#if canImport(FoundationModels)
    @Generable
    struct FactReading {
        @Guide(description: "2〜3 文字のラベル。金額、期日、相手、件名、場所、数量 など") var label: String
        @Guide(description: "短い値。20 文字以内。例: 1,284,000 円、11/30、田中さん。一覧や文は不可") var value: String
    }

    @Generable
    struct Reading {
        @Guide(description: "投げられた物の種類。request（返事が要る依頼）, info, document, image, memo, link のどれか") var kind: String
        @Guide(description: "20 文字以内の見出し。中身の要点（何の、誰から、いくら、いつ）。ファイル名の繰り返しは不可") var title: String
        @Guide(description: "重要な事実を 3 つまで。入力にある数字と固有名詞だけ", .count(0...3)) var facts: [FactReading]
        @Guide(description: "文書なら中身の要約を 1 文、60 文字以内。依頼やメモなら空") var summary: String
        @Guide(description: "期限や日時が入力にあれば ISO 8601 で（例 2026-11-30 または 2026-11-30T17:00）。なければ空") var dueDate: String
        @Guide(description: "いちばん役に立つ行き先。copy, open, translate, airdrop, zip, jpeg, resize, reveal, reminder, calendar, copyText のどれか、または空") var destination: String
    }

    /// モデルが返す英語の種類を、カードに出す日本語のラベルに。
    static let kindLabels: [String: String] = [
        "request": "依頼 · 返事が要る", "info": "情報", "information": "情報", "document": "書類",
        "image": "画像", "memo": "メモ", "link": "リンク",
    ]

    static func cleanReply(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["受け取ったあなたの返事：", "受け取ったあなたの返事:", "あなたの返事：", "あなたの返事:", "返事：", "返事:", "返信：", "返信:",
                       "Your reply to the sender:", "Your reply:", "Reply:"] where s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("\""), s.hasSuffix("\""), s.count > 2 { s = String(s.dropFirst().dropLast()) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("「") && s.hasSuffix("」") { s = String(s.dropFirst().dropLast()) }
        // 署名の穴埋め（[Your Name]、（あなたの名前））と、そのあとに何も無い結び（Best,）は落とす。貼ったまま送られないように
        var lines = s.components(separatedBy: "\n")
        let placeholder = { (t: String) -> Bool in
            (t.hasPrefix("[") && t.hasSuffix("]")) || (t.hasPrefix("<") && t.hasSuffix(">")) || (t.hasPrefix("（") && t.hasSuffix("）") && t.contains("名前"))
        }
        lines.removeAll { placeholder($0.trimmingCharacters(in: .whitespaces)) }
        while let last = lines.last?.trimmingCharacters(in: .whitespaces), last.isEmpty || (last.hasSuffix(",") && last.split(separator: " ").count <= 3 && lines.count > 1) {
            lines.removeLast()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 計測（make eval）で、落とした下書きと理由を見るため。普段は nil
    nonisolated(unsafe) static var trace: ((String) -> Void)?

    /// 英語の下書きの最後に付いた問い（"…by Friday. Is there a specific version?"）は落とす。前の文で返事になっている
    static func dropTrailingQuestion(_ draft: String) -> String {
        guard isEnglish(draft) else { return draft }
        var sentences: [String] = []
        var current = ""
        for ch in draft {
            current.append(ch)
            if ".!?".contains(ch) { sentences.append(current.trimmingCharacters(in: .whitespaces)); current = "" }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { sentences.append(rest) }
        while sentences.count > 1, sentences.last?.hasSuffix("?") == true { sentences.removeLast() }
        return sentences.joined(separator: " ")
    }

    /// 見出しの長さをそろえる。日本語は 40 文字。英語は 60 文字までで、語の途中では切らない（"…works for " のように切れていた）
    static func clipTitle(_ title: String) -> String {
        guard isEnglish(title) else { return String(title.prefix(40)) }
        guard title.count > 60 else { return title }
        let cut = String(title.prefix(60))
        guard let space = cut.lastIndex(of: " ") else { return cut }
        return String(cut[..<space]).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))
    }

    /// 下書きに、入力にない数字があるか。「12 月 10 日までに送ります」のような作り話を止める
    static func inventsNumbers(_ draft: String, input: String) -> Bool {
        let groups: (String) -> Set<String> = { s in
            let half = s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s
            return Set(half.replacingOccurrences(of: ",", with: "").split { !("0"..."9").contains($0) }.map(String.init))
        }
        return !groups(draft).isSubset(of: groups(input))
    }

    /// 日本語の文字がなく、英字が多い入力。返事を英語で書く
    static func isEnglish(_ text: String) -> Bool {
        let japanese = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) && $0.isASCII }.count
        return !japanese && letters >= 12
    }

    /// 入力の言い換えや、問いのままの文は下書きとして出さない。
    static func looksLikeReply(_ draft: String, to input: String) -> Bool {
        guard !draft.isEmpty else { return false }
        // 入力にない数字（日付、金額、時刻）を作った下書きは出さない
        if inventsNumbers(draft, input: input) { trace?("numbers: \(draft)"); return false }
        if isEnglish(draft) {
            // 問い返しは、頼まれた側の立場を取り違えていることが多い（「いつ送ってくれますか？」）
            if draft.trimmingCharacters(in: .whitespaces).hasSuffix("?") { trace?("question: \(draft)"); return false }
            // 英語は文字ではなく単語で比べる（英字は誰が書いても同じ文字の集まりになる）
            let words: (String) -> Set<String> = { Set($0.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 }) }
            let a = words(draft), b = words(input)
            guard !a.isEmpty else { return false }
            let ratio = Double(a.intersection(b).count) / Double(a.count)
            // 承諾の返事は頼まれた物の言葉を写す（"Sure, I'll send the quote by Friday."）。言い換えと見なすのは、
            // 頼みの形（could you、please）や三人称の言い換え（Mark asks…）が残っているときだけ。ほかは、ほぼ写しのときだけ
            let lower = " " + draft.lowercased() + " "
            let restating = [" could you ", " can you ", " would you ", " please ", " asks ", " asked ", " wants ", " requests ", " requested "]
                .contains { lower.contains($0) }
            // 自分の側の約束（I'll、Sure、works for me）は、頼まれた物の言葉を写しても返事になっている
            let commits = [" i'll ", " i will ", " i can ", " sure", " yes", " happy to", " no problem", " works for me",
                           " sounds good", " will do", " of course", " absolutely"].contains { lower.contains($0) }
            let ok = restating ? ratio < 0.6 : (commits || ratio < 0.9)
            if !ok { trace?("restates: \(draft)") }
            return ok
        }
        if draft.hasSuffix("？") || draft.hasSuffix("?") || draft.hasSuffix("ますか。") { trace?("question: \(draft)"); return false }
        // 言い換えかどうかは 2 文字の並びで見る。承諾の返事は日付や場所を写すので、文字の集まりでは似すぎる
        let bigrams: (String) -> Set<String> = { s in
            let c = Array(s.filter { !$0.isWhitespace && !$0.isPunctuation })
            return c.count < 2 ? [] : Set((0..<(c.count - 1)).map { String(c[$0]) + String(c[$0 + 1]) })
        }
        let a = bigrams(draft), b = bigrams(input)
        guard !a.isEmpty else { return false }
        let overlap = Double(a.intersection(b).count) / Double(a.count)
        if overlap >= 0.75 { trace?("restates: \(draft)") }
        return overlap < 0.75
    }

    /// 文が「頼み」か。モデルの種類をこれで確かめる（承知しました、ありがとう、は依頼ではない）。
    static func looksLikeRequest(_ text: String) -> Bool {
        let cues = ["？", "?", "ますか", "ください", "お願い", "いただけ", "もらえ", "依頼", "でしょうか", "教えて", "可能で", "いかがで"]
        let english = ["could you", "can you", "would you", "please", "let me know", "would it be possible"]
        let lower = text.lowercased()
        return cues.contains { text.contains($0) } || english.contains { lower.contains($0) }
    }

    /// 決まった返事。送り主の名前が読めれば宛名に入れる。
    static func holdingReply(to body: String) -> String {
        if isEnglish(body) {
            let name = body.range(of: #"(?i)this is ([A-Z][a-z]+)"#, options: .regularExpression)
                .map { String(body[$0]).split(separator: " ").last.map(String.init) ?? "" } ?? ""
            return name.isEmpty ? "Thanks for your message. I'll check and get back to you soon." : "Hi \(name), thanks for your message. I'll check and get back to you soon."
        }
        var name = ""
        for marker in ["です。", "です、", "と申します"] {
            if let r = body.range(of: marker) {
                let head = body[..<r.lowerBound]
                let candidate = head.split(whereSeparator: { "。、\n 　".contains($0) }).last.map(String.init) ?? ""
                if (1...6).contains(candidate.count), !candidate.contains("お世話") { name = candidate; break }
            }
        }
        return name.isEmpty ? "ご連絡ありがとうございます。確認して、お返事します。" : "\(name)さん、ご連絡ありがとうございます。確認して、お返事します。"
    }

    /// はっきりした頼みの言い回し。
    static func asksClearly(_ text: String) -> Bool {
        let cues = ["お願いします", "お願いいたします", "ください", "いただけますか", "いただけますでしょうか", "できますか", "もらえますか"]
        let english = ["could you", "can you", "would you", "please send", "please let me know"]
        let lower = text.lowercased()
        return cues.contains { text.contains($0) } || english.contains { lower.contains($0) }
    }

    /// 短い箇条書きや TODO はメモ。
    static func looksLikeMemo(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let heads = ["TODO", "todo", "メモ", "アイデア", "買い物", "やること", "- ", "・", "1.", "①"]
        if heads.contains(where: { t.hasPrefix($0) }) { return true }
        let sentences = t.filter { $0 == "。" }.count
        return sentences == 0 && !looksLikeRequest(t) && t.count <= 60
    }

    /// 今日の日付。相対的な日付（来週の金曜、明日）をモデルが解くために渡す。
    static func todayLine(_ now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ja_JP")
        f.dateFormat = "yyyy-MM-dd（EEE）"
        return "今日は \(f.string(from: now)) です。"
    }

    /// 入力に日時らしい語があるときだけ、期限を信じる。
    static func mentionsTime(_ input: String) -> Bool {
        let words = ["月", "日", "時", "/", "今日", "明日", "明後日", "来週", "今週", "来月", "週末", "曜", "まで", "期限", "納期", "締切", "締め切り"]
        if words.contains(where: { input.contains($0) }) && input.contains(where: { $0.isNumber }) { return true }
        // 英語は曜日や月の名前だけでも日付になる。文に日付が読めるかで決める
        return isEnglish(input) && DateResolver.resolve(in: input) != nil
    }

    /// モデルは年を間違えやすい（学習時の年を書く）。今年に寄せ、60 日以上過ぎていれば来年にする。
    static func fixYear(_ date: Date, now: Date = Date()) -> Date {
        let cal = Calendar.current
        let year = cal.component(.year, from: now)
        var comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        if comps.year != year { comps.year = year }
        guard var fixed = cal.date(from: comps) else { return date }
        if fixed < now.addingTimeInterval(-60 * 24 * 3600) {
            comps.year = year + 1
            fixed = cal.date(from: comps) ?? fixed
        }
        return fixed
    }

    /// 事実は入力にある言葉だけ。モデルが作った言葉は捨てる。
    static func grounded(_ value: String, in input: String) -> Bool {
        func strip(_ s: String) -> String { String(s.filter { !$0.isWhitespace && !$0.isPunctuation && $0 != "（" && $0 != "）" }) }
        let v = strip(value), i = strip(input)
        guard !v.isEmpty else { return false }
        if i.contains(v) { return true }
        let digits = v.filter { $0.isNumber }
        return digits.count >= 2 && i.contains(digits)
    }

    static func parseDate(_ s: String) -> Date? {
        let trimmed = s.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }
        for format in ["yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd", "yyyy/MM/dd"] {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = .current
            f.dateFormat = format
            if let d = f.date(from: trimmed) { return format.contains("HH") ? d : Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: d) }
        }
        return nil
    }

    /// モデルが読めなかったときの、規則だけの読み。
    static func plainReading(_ item: Item, body: String) -> Understanding {
        if item.kind == .url, let link = plainLink(item) { return link }
        let content = item.text ?? item.extractedText ?? ""
        var kind: String
        switch item.kind {
        case .image: kind = "image"
        case .url: kind = "link"
        case .file: kind = asksClearly(content) ? "request" : "document"
        case .text: kind = (looksLikeRequest(content) || asksClearly(content)) ? "request" : (looksLikeMemo(content) ? "memo" : "info")
        }
        if item.kind == .text, kind == "memo", asksClearly(content) { kind = "request" }
        let firstLine = content.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let stem = (item.title as NSString).deletingPathExtension
        // メールは件名を見出しに（1 行目は「From: 差出人」）
        let title = item.mail != nil ? item.title : (item.kind == .text ? String(firstLine.prefix(40)) : stem)
        var facts: [Fact] = []
        if let amount = AmountResolver.resolve(in: content) { facts.append(Fact(label: amount.label, value: amount.value)) }
        var due: Date?
        var timed = false
        if let resolved = DateResolver.resolve(in: content, now: item.mail?.date ?? Date()), item.kind == .text || resolved.date > Date() {
            due = resolved.date
            timed = resolved.hasTime
        }
        var u = Understanding(kind: kindLabels[kind] ?? kind, title: title.isEmpty ? item.title : title, suggestedDestination: nil,
                              draft: kind == "request" && item.kind == .text ? holdingReply(to: content) : nil, facts: facts,
                              summary: nil, dueDate: due)
        u.dueHasTime = due == nil ? nil : timed
        return u
    }

    /// リンクの決まった読み。サイトと、URL の最後の部分。モデルを使わない。
    static func plainLink(_ item: Item) -> Understanding? {
        guard let s = item.text, let url = URL(string: s), let host = url.host else { return nil }
        let last = url.pathComponents.filter { $0 != "/" }.last?.removingPercentEncoding ?? ""
        let name = last.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
        let site = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return Understanding(kind: kindLabels["link"] ?? "リンク", title: name.isEmpty ? site : "\(name) · \(site)", suggestedDestination: Destinations.open.id,
                             draft: nil, facts: [Fact(label: "サイト", value: site)], summary: nil, dueDate: nil)
    }

    static func makeIfAvailable() -> FoundationModelsUnderstander? {
        guard case .available = SystemLanguageModel.default.availability else { return nil }
        return FoundationModelsUnderstander()
    }

    /// 読みの指示。言葉ごとに例を変える（例の言葉で答えがちなので）。
    func readingInstructions(now: Date = Date()) -> String {
        let common = """
            You read things a person dropped into a pocket on their Mac and help them act on it. \
            The person is the RECIPIENT of any message in the input; the sender is someone else. \
            Never invent facts, names, files or numbers that are not in the input. \
            \(Self.todayLine(now)) Resolve relative dates (来週の金曜, 明日, next Friday, tomorrow) from today and write them in ISO 8601 with this year. \
            The title is a summary (who asks what, or what the document says) with the key number, person or date. \
            Never copy a sentence of the input into the title. Facts are short words copied from the input, never sentences.
            """
        switch language {
        case .japanese:
            return common + """
                 Be brief and concrete. Reply in Japanese.

                Example input: 田中です。来週の金曜に打ち合わせできますか？
                Example title: 田中さんから、来週金曜の打ち合わせの打診
                Example facts: 相手 = 田中さん, 日時 = 来週の金曜
                Example input: ファイル名: 見積書.pdf  --- 中身 --- 合計金額 1,284,000 円 納期 2026 年 11 月 30 日
                Example title: 見積書 · 合計 1,284,000 円、納期 11/30
                Example facts: 金額 = 1,284,000 円, 納期 = 11/30
                Example dueDate: 2026-11-30
                """
        case .english:
            return common + """
                 Be brief and concrete. Write the title, fact labels and summary in English, even when the input is in another language. \
                Copy fact values exactly as they appear in the input.

                Example input: Hi, this is Mark. Can we meet next Friday at 3pm?
                Example title: Mark asks to meet next Friday at 3pm
                Example facts: From = Mark, When = next Friday 3pm
                Example input: File name: Quote.pdf  --- contents --- Total $12,840.00 Delivery November 30, 2026
                Example title: Quote · total $12,840.00, delivery 11/30
                Example facts: Total = $12,840.00, Delivery = 11/30
                Example dueDate: 2026-11-30
                """
        }
    }

    func understand(_ item: Item) async throws -> Understanding? {
        let body: String
        switch item.kind {
        case .text, .url:
            body = String((item.text ?? item.title).prefix(3000))
        case .file, .image:
            if let text = item.extractedText {
                body = "ファイル名: \(item.title)（\(item.subtitle)）\n--- 中身 ---\n" + String(text.prefix(2500))
            } else {
                body = "ファイル名: \(item.title)（\(item.subtitle)）"
            }
        }
        // メールは送られた日から数える（「明日まで」は送った日の翌日）。ほかは今日から
        let now = item.mail?.date ?? Date()
        let session = LanguageModelSession(instructions: readingInstructions(now: now))
        let r: Reading
        do {
            r = try await session.respond(to: body, generating: Reading.self, options: GenerationOptions(maximumResponseTokens: 320)).content
        } catch {
            // 型どおりに書き切れなかった（長すぎる、途中で切れた）。決まった選び方で、もう一度だけ短く読む
            let retry = LanguageModelSession(instructions: "Read the input and fill the fields briefly in \(language == .japanese ? "Japanese" : "English"). Facts: at most 2 short words copied from the input.")
            do {
                r = try await retry.respond(to: String(body.prefix(1200)), generating: Reading.self,
                                            options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 240)).content
            } catch {
                // リンクは決まった読みで返す（URL だけでは中身が分からないので、場所と名前だけ）
                if item.kind == .url, let link = Self.plainLink(item) { return link }
                // それでも読めなければ、規則だけで最低限を返す（種類、見出し、金額、期限、依頼なら決まった返事）。何も付かないよりよい
                Self.trace?("plain reading: \(error)")
                return Self.plainReading(item, body: body)
            }
        }
        var modelKind = r.kind.lowercased()
        // 種類はモデルの答えを、入力の形で確かめる。URL はリンク。頼みの言葉がなければ依頼ではない。短い箇条書きはメモ
        // 知らない種類（error、todo など）は、頼みの有無でまず依頼か情報に寄せる。そのあと文の形（メモなど）で確かめる
        if ["response", "reply", "answer", "acknowledgement", "thanks"].contains(modelKind) { modelKind = "info" }
        if Self.kindLabels[modelKind] == nil {
            // ファイルは書類に（依頼と言い切れるとき以外）。文は頼みの有無で
            modelKind = item.kind == .text ? (Self.looksLikeRequest(body) ? "request" : "info") : "document"
        }
        if item.kind == .url { modelKind = "link" }
        else if item.kind == .image { modelKind = "image" }
        else if item.kind == .file, modelKind != "request" { modelKind = "document" }
        else if item.kind == .text {
            if modelKind == "request", !Self.looksLikeRequest(body) { modelKind = "info" }
            // 「確認お願いします」「送っていただけますか」のような、はっきりした頼みは依頼にする（モデルが情報と読んでも）
            if modelKind == "info", Self.asksClearly(body) { modelKind = "request" }
            if modelKind != "request", Self.looksLikeMemo(body) { modelKind = "memo" }
            if modelKind == "document" { modelKind = Self.looksLikeMemo(body) ? "memo" : "info" }
        }
        let isRequest = modelKind == "request"
        // 依頼だけ、返事の下書きを別の呼び出しで作る。立場を取り違えにくい
        var draft = ""
        let english = Self.isEnglish(body)
        if isRequest, english, item.kind == .text || item.kind == .url {
            // 英語のメールには英語で返す
            let replySession = LanguageModelSession(instructions: """
                You RECEIVED the following message. Write only your reply to the sender, in English, in at most 2 sentences. \
                Accept, decline, or ask exactly one question. Do not restate the request. Start with the sender's first name if it is given.
                Example: "Hi, this is Mark. Could you send me the report by Friday?" -> "Hi Mark, sure, I'll send it by Friday."
                Example: "Can you review the slides before Monday's meeting?" -> "Sure, I'll review them and send comments before Monday."
                """)
            for attempt in 0..<2 where !Self.looksLikeReply(draft, to: body) {
                let options = GenerationOptions(samplingMode: attempt == 0 ? nil : .greedy, maximumResponseTokens: 100)
                let framed = "Message you received:\n\(body)\n\nYour reply to the sender (you are the one being asked):"
                if let reply = try? await replySession.respond(to: framed, options: options) { draft = Self.dropTrailingQuestion(Self.cleanReply(reply.content)) }
            }
            // それでも問い返しや言い換えなら、日本語と同じく、承諾の 1 文だけを頼む（決まった返事に落ちる前に）
            if !Self.looksLikeReply(draft, to: body) {
                let again = LanguageModelSession(instructions: """
                    You RECEIVED the following message. Write a one-sentence reply that accepts the request, in English. \
                    Start with "Hi" and the sender's first name if it is given. Use only dates and numbers that appear in the message. Do not ask a question.
                    """)
                if let reply = try? await again.respond(to: "Message you received:\n\(body)\n\nYour one-sentence reply:",
                                                        options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 80)) {
                    let second = Self.dropTrailingQuestion(Self.cleanReply(reply.content))
                    if Self.looksLikeReply(second, to: body) { draft = second }
                }
            }
        } else if isRequest, item.kind == .text || item.kind == .url {
            let replySession = LanguageModelSession(instructions: """
                あなたは次のメッセージを「受け取った人」です。送り主に返す返事だけを書いてください。 \
                2 文以内。承諾するか、断るか、1 つだけ確認する。依頼の言い換えや、相手への頼みごとは書かない。 \
                入力にない日付、金額、約束を作らない。 \
                相手の名前で始める。日本語。
                例: 入力「田中です。来週の金曜に打ち合わせできますか？」→ 返事「田中さん、来週の金曜で大丈夫です。時間はお任せします。」
                例: 入力「鈴木です。見積の期限、10/24 まで延ばせますか？」→ 返事「鈴木さん、10/24 までで問題ありません。更新版をお待ちしています。」
                例: 入力「加藤です。忘年会、12/19 か 12/20 のどちらが都合いいですか？」→ 返事「加藤さん、12/19 でお願いします。」
                例: 入力「ログイン画面でエラーが出ます。確認お願いします。」→ 返事「ご連絡ありがとうございます。確認して、分かり次第お知らせします。」
                """)
            let framed = "送り主から届いたメッセージ:\n\(body)\n\n受け取ったあなたの返事:"
            if let reply = try? await replySession.respond(to: framed, options: GenerationOptions(maximumResponseTokens: 120)) {
                draft = Self.cleanReply(reply.content)
            }
            if !Self.looksLikeReply(draft, to: body) {
                let again = LanguageModelSession(instructions: "あなたは次のメッセージを受け取った人です。送り主に返す承諾の返事を、相手の名前で始めて 1 文だけ書いてください。日付や数字は入力にある物だけを使う。日本語。")
                if let reply = try? await again.respond(to: "送り主から届いたメッセージ:\n\(body)\n\n受け取ったあなたの返事:", options: GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 80)) {
                    let second = Self.cleanReply(reply.content)
                    if Self.looksLikeReply(second, to: body) { draft = second }
                }
            }
        }
        let destination = Destinations.destination(id: r.destination)?.id
        let kindLabel = Self.kindLabels[modelKind] ?? r.kind
        // それでも下書きが無ければ、決まった返事（受け取りと、確認して返すこと）。何も約束しないので、外れない
        if isRequest, item.kind == .text, !Self.looksLikeReply(draft, to: body) {
            draft = Self.holdingReply(to: body)
            Self.trace?("fallback: \(draft)")
        }
        let allowDraft = isRequest && Self.looksLikeReply(draft, to: body)
        let unknown: Set<String> = ["不明", "なし", "未定", "未記載", "記載なし", "n/a", "none", "unknown", "-", "—"]
        var facts = r.facts
            .filter { !$0.label.isEmpty && !$0.value.isEmpty && !unknown.contains($0.value.trimmingCharacters(in: .whitespaces).lowercased()) }
            .filter { $0.value != $0.label && !$0.value.contains("。") && $0.value.count <= 20 && Self.grounded($0.value, in: body) }
            .prefix(3)
            .map { Fact(label: String($0.label.prefix(Self.isEnglish($0.label) || $0.label.allSatisfy(\.isASCII) ? 14 : 6)), value: String($0.value.prefix(24))) }
        // お金は規則で読む。言葉の付いた金額（合計、報酬、謝礼）があり、モデルの事実に無ければ、お金らしい事実を差し替えて先頭に置く
        var wrongAmounts: [String] = []
        if let amount = AmountResolver.resolve(in: body) {
            let digits = amount.value.filter(\.isNumber)
            if let i = facts.firstIndex(where: { $0.value.filter(\.isNumber) == digits }) {
                // 同じ金額なら、入力に書いてあるとおりの形（88,000 円、$1,296.00）で見せる
                facts[i] = Fact(label: facts[i].label, value: amount.value)
            } else {
                let moneyLabels = ["金額", "合計", "料金", "価格", "報酬", "謝礼", "代金", "費用", "総額", "支払", "total", "amount", "price", "fee", "cost", "due", "balance"]
                let currency = ["円", "¥", "$", "€", "£"]
                let isMoney: (Fact) -> Bool = { f in
                    moneyLabels.contains { f.label.lowercased().contains($0) } || currency.contains { f.value.contains($0) }
                }
                wrongAmounts = facts.filter(isMoney).map(\.value)
                facts.removeAll(where: isMoney)
                facts.insert(Fact(label: amount.label, value: amount.value), at: 0)
                facts = Array(facts.prefix(3))
            }
        }
        // モデルの日付は、文に出てくる日のときだけ信じる（例文の日付を写すことがある）。外れていたら、文の日付で置き換える。
        // 年はモデルが学習時の年を書きがちなので今年に寄せるが、文に書いてある年（2027 年 10 月 31 日）はそのまま
        let modelDate = Self.mentionsTime(body) ? Self.parseDate(r.dueDate) : nil
        let modelSawDate = modelDate != nil
        var dueDate: Date? = nil
        // 時刻まで書いてあったか（モデルの ISO 8601 に T があるか、規則で読んだ時刻があるか）
        var dueHasTime = r.dueDate.contains("T")
        if let d = modelDate {
            if DateResolver.isMentioned(d, in: body, now: now) { dueDate = d }
            else if case let fixed = Self.fixYear(d, now: now), DateResolver.isMentioned(fixed, in: body, now: now) { dueDate = fixed }
        }
        if modelSawDate, dueDate == nil, let resolved = DateResolver.resolve(in: body, now: now) { dueDate = resolved.date; dueHasTime = resolved.hasTime }
        // 相対的な日付（来週の火曜、明日 10 時）はモデルが取り違える。文に日付の語があれば DateResolver が勝つ。
        // 長い文書（PDF の本文）は日付だらけなので、モデルが期限を出さなかった短い依頼の穴埋めだけにする
        if let resolved = DateResolver.resolve(in: body, now: now),
           item.kind == .text || item.kind == .url || (dueDate == nil && isRequest && body.count <= 400) {
            dueDate = resolved.date
            dueHasTime = resolved.hasTime
        }
        // ファイルと画像でモデルが日付を出さなかったときは、文の中のこれからの日付で補う（予定表、旅程、請求書の期限）。過ぎた日付（レシート）は使わない
        if dueDate == nil, item.kind == .file || item.kind == .image, let resolved = DateResolver.resolve(in: body), resolved.date > Date() {
            dueDate = resolved.date
            dueHasTime = resolved.hasTime
        }
        // 依頼の要約は言い換えになりがちなので出さない。文書でも入力の言い換えなら出さない
        var summary = r.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if isRequest || !Self.looksLikeReply(summary, to: body) { summary = "" }
        // 見出しがファイル名のままなら、事実から作る。依頼の見出しが問いのままなら、相手と事実から作る
        var title = r.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if isRequest, title.hasSuffix("？") || title.hasSuffix("?") || title.contains("ますか") || title.contains("ください") {
            let who = facts.first { $0.label.contains("相手") || $0.label.contains("差出") }?.value
            let rest = facts.filter { !$0.label.contains("相手") && !$0.label.contains("差出") }.prefix(2).map { "\($0.label) \($0.value)" }
            let made = ([who.map { "\($0)から" }].compactMap { $0 } + rest).joined(separator: " · ")
            if !made.isEmpty { title = made }
        }
        let stem = (item.title as NSString).deletingPathExtension
        if (item.kind == .file || item.kind == .image), (title.isEmpty || title == stem || title == item.title), !facts.isEmpty {
            title = ([stem] + facts.prefix(2).map(\.value)).joined(separator: " · ")
        }
        if item.kind == .url, title.isEmpty || title == item.title { title = item.text ?? item.title }
        // 依頼の見出しは送り主から受け取った側の立場で。「中村です。…」なのに「中村さんへ」と書いたら「中村さんから」に
        if isRequest, let r = title.range(of: "さんへ") {
            let name = String(title[..<r.lowerBound]).components(separatedBy: CharacterSet(charactersIn: "、 ,")).last ?? ""
            if !name.isEmpty, body.hasPrefix(name) || body.contains(name + "です") || body.lowercased().contains(name.lowercased()) {
                title.replaceSubrange(r, with: "さんから")
            }
        }
        // 見出しに取り違えた金額が入っていたら、正しい金額に
        if let right = facts.first?.value { for wrong in wrongAmounts where title.contains(wrong) { title = title.replacingOccurrences(of: wrong, with: right) } }
        var understanding = Understanding(kind: kindLabel, title: Self.clipTitle(title), suggestedDestination: destination,
                                          draft: (allowDraft && !draft.isEmpty) ? draft : nil, facts: Array(facts),
                                          summary: summary.isEmpty ? nil : String(summary.prefix(90)), dueDate: dueDate)
        understanding.dueHasTime = dueDate == nil ? nil : dueHasTime
        return understanding
    }
#else
    static func makeIfAvailable() -> FoundationModelsUnderstander? { nil }
    func understand(_ item: Item) async throws -> Understanding? { nil }
#endif
}
