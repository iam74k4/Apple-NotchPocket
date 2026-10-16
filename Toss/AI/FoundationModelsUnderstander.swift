import Foundation
import TossCore
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 投げられた物を Apple Intelligence（端末内の Foundation Models）で読む。
/// 返すのは種類、見出し、事実 3 つまで、1 文の要約、期限、提案する行き先 1 つ、依頼なら返事の下書き。自由文は返させない。
/// 非対応機では makeIfAvailable が nil を返し、アプリは素のポケットとして動く。
struct FoundationModelsUnderstander: Understander {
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
        for prefix in ["返事：", "返事:", "返信：", "返信:"] where s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("「") && s.hasSuffix("」") { s = String(s.dropFirst().dropLast()) }
        return s
    }

    /// 入力の言い換えや、問いのままの文は下書きとして出さない。
    static func looksLikeReply(_ draft: String, to input: String) -> Bool {
        guard !draft.isEmpty else { return false }
        if draft.hasSuffix("？") || draft.hasSuffix("?") || draft.hasSuffix("ますか。") { return false }
        let a = Set(draft.filter { !$0.isWhitespace && !$0.isPunctuation })
        let b = Set(input.filter { !$0.isWhitespace && !$0.isPunctuation })
        guard !a.isEmpty else { return false }
        let overlap = Double(a.intersection(b).count) / Double(a.count)
        return overlap < 0.8
    }

    /// 文が「頼み」か。モデルの種類をこれで確かめる（承知しました、ありがとう、は依頼ではない）。
    static func looksLikeRequest(_ text: String) -> Bool {
        let cues = ["？", "?", "ますか", "ください", "お願い", "いただけ", "もらえ", "依頼", "でしょうか", "教えて", "可能で", "いかがで"]
        return cues.contains { text.contains($0) }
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
        return words.contains { input.contains($0) } && input.contains { $0.isNumber }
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
        let session = LanguageModelSession(instructions: """
            You read things a person dropped into a pocket on their Mac and help them act on it. \
            The person is the RECIPIENT of any message in the input; the sender is someone else. \
            Be brief and concrete. Reply in Japanese. Never invent facts, names, files or numbers that are not in the input. \
            \(Self.todayLine()) Resolve relative dates (来週の金曜, 明日) from today and write them in ISO 8601 with this year. \
            The title is a summary (who asks what, or what the document says) with the key number, person or date. \
            Never copy a sentence of the input into the title. Facts are short words copied from the input, never sentences.

            Example input: 田中です。来週の金曜に打ち合わせできますか？
            Example title: 田中さんから、来週金曜の打ち合わせの打診
            Example facts: 相手 = 田中さん, 日時 = 来週の金曜
            Example input: ファイル名: 見積書.pdf  --- 中身 --- 合計金額 1,284,000 円 納期 2026 年 11 月 30 日
            Example title: 見積書 · 合計 1,284,000 円、納期 11/30
            Example facts: 金額 = 1,284,000 円, 納期 = 11/30
            Example dueDate: 2026-11-30
            """)
        let r: Reading
        do {
            r = try await session.respond(to: body, generating: Reading.self, options: GenerationOptions(maximumResponseTokens: 320)).content
        } catch {
            // 型どおりに書き切れなかった（長すぎる、途中で切れた）。決まった選び方で、もう一度だけ短く読む
            let retry = LanguageModelSession(instructions: "Read the input and fill the fields briefly in Japanese. Facts: at most 2 short words copied from the input.")
            do {
                r = try await retry.respond(to: String(body.prefix(1200)), generating: Reading.self,
                                            options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 240)).content
            } catch {
                // リンクは決まった読みで返す（URL だけでは中身が分からないので、場所と名前だけ）
                if item.kind == .url, let link = Self.plainLink(item) { return link }
                throw error
            }
        }
        var modelKind = r.kind.lowercased()
        // 種類はモデルの答えを、入力の形で確かめる。URL はリンク。頼みの言葉がなければ依頼ではない。短い箇条書きはメモ
        if item.kind == .url { modelKind = "link" }
        else if item.kind == .image { modelKind = "image" }
        else if item.kind == .file, modelKind != "request" { modelKind = "document" }
        else if ["response", "reply", "answer", "acknowledgement", "thanks"].contains(modelKind) { modelKind = "info" }
        else if item.kind == .text {
            if modelKind == "request", !Self.looksLikeRequest(body) { modelKind = "info" }
            if modelKind != "request", Self.looksLikeMemo(body) { modelKind = "memo" }
            if modelKind == "document" { modelKind = Self.looksLikeMemo(body) ? "memo" : "info" }
        }
        let isRequest = modelKind == "request"
        // 依頼だけ、返事の下書きを別の呼び出しで作る。立場を取り違えにくい
        var draft = ""
        if isRequest, item.kind == .text || item.kind == .url {
            let replySession = LanguageModelSession(instructions: """
                あなたは次のメッセージを「受け取った人」です。送り主に返す返事だけを書いてください。 \
                2 文以内。承諾するか、断るか、1 つだけ確認する。依頼の言い換えや、相手への頼みごとは書かない。 \
                相手の名前で始める。日本語。
                例: 入力「田中です。来週の金曜に打ち合わせできますか？」→ 返事「田中さん、来週の金曜で大丈夫です。時間はお任せします。」
                例: 入力「鈴木です。見積の期限、10/24 まで延ばせますか？」→ 返事「鈴木さん、10/24 までで問題ありません。更新版をお待ちしています。」
                例: 入力「加藤です。忘年会、12/19 か 12/20 のどちらが都合いいですか？」→ 返事「加藤さん、12/19 でお願いします。」
                例: 入力「ログイン画面でエラーが出ます。確認お願いします。」→ 返事「ご連絡ありがとうございます。確認して、分かり次第お知らせします。」
                """)
            if let reply = try? await replySession.respond(to: body, options: GenerationOptions(maximumResponseTokens: 120)) {
                draft = Self.cleanReply(reply.content)
            }
            if !Self.looksLikeReply(draft, to: body) {
                let again = LanguageModelSession(instructions: "あなたは次のメッセージを受け取った人です。送り主に返す承諾の返事を、相手の名前で始めて 1 文だけ書いてください。日本語。")
                if let reply = try? await again.respond(to: body, options: GenerationOptions(maximumResponseTokens: 80)) {
                    let second = Self.cleanReply(reply.content)
                    if Self.looksLikeReply(second, to: body) { draft = second }
                }
            }
        }
        let destination = Destinations.destination(id: r.destination)?.id
        let kindLabel = Self.kindLabels[modelKind] ?? r.kind
        let allowDraft = isRequest && Self.looksLikeReply(draft, to: body)
        let unknown: Set<String> = ["不明", "なし", "未定", "未記載", "記載なし", "n/a", "none", "unknown", "-", "—"]
        var facts = r.facts
            .filter { !$0.label.isEmpty && !$0.value.isEmpty && !unknown.contains($0.value.trimmingCharacters(in: .whitespaces).lowercased()) }
            .filter { $0.value != $0.label && !$0.value.contains("。") && $0.value.count <= 20 && Self.grounded($0.value, in: body) }
            .prefix(3)
            .map { Fact(label: String($0.label.prefix(6)), value: String($0.value.prefix(24))) }
        // お金は規則で読む。言葉の付いた金額（合計、報酬、謝礼）があり、モデルの事実に無ければ、お金らしい事実を差し替えて先頭に置く
        var wrongAmounts: [String] = []
        if let amount = AmountResolver.resolve(in: body) {
            let digits = amount.value.filter(\.isNumber)
            if !facts.contains(where: { $0.value.filter(\.isNumber) == digits }) {
                let moneyLabels = ["金額", "合計", "料金", "価格", "報酬", "謝礼", "代金", "費用", "総額", "支払"]
                let isMoney: (Fact) -> Bool = { f in moneyLabels.contains { f.label.contains($0) } || f.value.contains("円") || f.value.contains("¥") }
                wrongAmounts = facts.filter(isMoney).map(\.value)
                facts.removeAll(where: isMoney)
                facts.insert(Fact(label: amount.label, value: amount.value), at: 0)
                facts = Array(facts.prefix(3))
            }
        }
        var dueDate = Self.mentionsTime(body) ? Self.parseDate(r.dueDate).map { Self.fixYear($0) } : nil
        // モデルの日付は、文に出てくる日のときだけ信じる（例文の日付を写すことがある）。外れていたら、文の日付で置き換える
        let modelSawDate = dueDate != nil
        if let d = dueDate, !DateResolver.isMentioned(d, in: body) { dueDate = nil }
        if modelSawDate, dueDate == nil, let resolved = DateResolver.resolve(in: body) { dueDate = resolved.date }
        // 相対的な日付（来週の火曜、明日 10 時）はモデルが取り違える。文に日付の語があれば DateResolver が勝つ。
        // 長い文書（PDF の本文）は日付だらけなので、モデルが期限を出さなかった短い依頼の穴埋めだけにする
        if let resolved = DateResolver.resolve(in: body),
           item.kind == .text || item.kind == .url || (dueDate == nil && isRequest && body.count <= 400) {
            dueDate = resolved.date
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
        // 見出しに取り違えた金額が入っていたら、正しい金額に
        if let right = facts.first?.value { for wrong in wrongAmounts where title.contains(wrong) { title = title.replacingOccurrences(of: wrong, with: right) } }
        return Understanding(kind: kindLabel, title: String(title.prefix(40)), suggestedDestination: destination,
                             draft: (allowDraft && !draft.isEmpty) ? draft : nil, facts: Array(facts),
                             summary: summary.isEmpty ? nil : String(summary.prefix(90)), dueDate: dueDate)
    }
#else
    static func makeIfAvailable() -> FoundationModelsUnderstander? { nil }
    func understand(_ item: Item) async throws -> Understanding? { nil }
#endif
}
