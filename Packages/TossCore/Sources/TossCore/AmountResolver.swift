import Foundation

/// 金額を決定的に読む。「合計 1,300」「合計金額: 1,284,000 円」「報酬: 月額 500,000 円」「謝礼は 3 万円」。
/// モデルはレシートのお釣りを金額にすることがある。お金は取り違えると困るので、言葉が付いた金額を規則で拾う。
public enum AmountResolver {
    public struct Amount: Equatable, Sendable {
        /// チップのラベル（合計、報酬、謝礼 …）
        public var label: String
        /// 入力に書いてあるとおりの値（「1,300」「3 万円」「1,284,000 円」）
        public var value: String
    }

    /// 強いほど先。お釣り、お預かり、小計は拾わない。
    static let keys: [(words: [String], label: String)] = [
        (["合計金額", "ご請求金額", "請求金額", "お支払金額", "お支払い金額", "総額", "合計", "Grand total", "Amount due", "Balance due", "Total due", "Total", "TOTAL", "total"], "合計"),
        (["税込", "報酬", "月額", "年額", "謝礼", "費用", "料金", "価格", "予算", "見積額", "金額", "代金", "Fee", "Price", "Amount"], ""),
    ]
    static let ignored = ["お釣り", "おつり", "お釣", "釣銭", "お預かり", "お預り", "預り", "小計", "割引", "値引", "Subtotal", "SUBTOTAL", "subtotal", "Sub total", "Change", "CHANGE", "Discount"]

    /// いちばん確からしい金額を 1 つ。言葉の付いた金額がなければ nil（裸の数字は拾わない）。
    public static func resolve(in text: String) -> Amount? {
        let s = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let lines = s.components(separatedBy: CharacterSet.newlines.union(CharacterSet(charactersIn: "/。")))
        // 強い言葉から順に、全部の行を探す（行の順で先に見つかった弱い言葉に負けない）
        for (rank, group) in keys.enumerated() {
            for word in group.words {
                for line in lines {
                    guard let r = line.range(of: word) else { continue }
                    // 言葉の前に「お釣り」などが付く行は飛ばす
                    if ignored.contains(where: { line.contains($0) && line.range(of: $0)!.lowerBound < r.lowerBound }) { continue }
                    let tail = String(line[r.upperBound...].prefix(24))
                    let currency = ["¥", "円", "$", "€", "£"].contains { tail.contains($0) }
                    guard let value = firstAmount(in: tail, requireYen: rank > 0 && !currency) else { continue }
                    let label = group.label.isEmpty ? word : group.label
                    return Amount(label: label, value: value)
                }
            }
        }
        return nil
    }

    /// 「: 月額 500,000 円（税別）」から「500,000 円」。円や万円が付いていればそこまで含める。
    static func firstAmount(in tail: String, requireYen: Bool) -> String? {
        let pattern = #"[¥￥$€£]?\s?(\d{1,3}(,\d{3})+|\d+)(\.\d+)?(\s?(万|千|億))?\s?(円)?"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = tail as NSString
        for m in re.matches(in: tail, range: NSRange(location: 0, length: ns.length)) {
            var value = ns.substring(with: m.range).trimmingCharacters(in: .whitespaces)
            let hasYen = value.contains("円") || value.contains("¥") || value.contains("￥") || value.contains("$") || value.contains("€") || value.contains("£")
            // 金額でない数字（「2 名」「3 回」）を避ける。円が無いなら、3 桁以上か桁区切りがあること
            let digits = value.filter(\.isNumber)
            if !hasYen && (requireYen || digits.count < 3) { continue }
            if value.hasSuffix("万") || value.hasSuffix("千") || value.hasSuffix("億") { value += "円" }
            return value
        }
        return nil
    }
}
