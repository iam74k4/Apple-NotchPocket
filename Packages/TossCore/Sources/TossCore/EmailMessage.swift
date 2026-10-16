import Foundation

/// メール 1 通（Mail の一覧から引いて出てくる .eml）。差出人、件名、日付と、読める本文だけ。
/// ヘッダの折り返し、RFC 2047 の符号化（=?ISO-2022-JP?B?…?=）、MIME の入れ子、quoted-printable と base64、
/// 日本語の文字コード（ISO-2022-JP、Shift_JIS、EUC-JP）を解く。添付は読まない。引用された過去のやり取りは落とす。
public struct EmailMessage: Sendable, Equatable {
    public var fromName: String?
    public var fromAddress: String?
    public var replyTo: String?
    public var subject: String?
    public var date: Date?
    public var messageID: String?
    public var body: String

    /// 返事の宛先。Reply-To があればそれ
    public var replyAddress: String? { replyTo ?? fromAddress }

    /// 本文は先頭のこれだけ（読むのは先頭なので足りる）
    public static let bodyLimit = 8000

    public init(fromName: String? = nil, fromAddress: String? = nil, replyTo: String? = nil, subject: String? = nil,
                date: Date? = nil, messageID: String? = nil, body: String) {
        self.fromName = fromName
        self.fromAddress = fromAddress
        self.replyTo = replyTo
        self.subject = subject
        self.date = date
        self.messageID = messageID
        self.body = body
    }

    /// メールでなければ nil（ヘッダの塊が無い、差出人も件名も日付も無い）
    public static func parse(_ data: Data) -> EmailMessage? {
        guard let (headerData, bodyData) = splitHeader(data) else { return nil }
        let headers = parseHeaders(headerData)
        guard !headers.isEmpty else { return nil }
        let from = headers["from"].map(parseAddress)
        let subject = headers["subject"].map(decodeWords).map { $0.trimmingCharacters(in: .whitespaces) }
        let date = headers["date"].flatMap(parseDate)
        guard from != nil || subject != nil || date != nil else { return nil }
        let text = MIMEPart(headers: headers, body: bodyData).text() ?? ""
        let body = String(stripQuotes(text).prefix(bodyLimit))
        return EmailMessage(fromName: from?.name, fromAddress: from?.address,
                            replyTo: headers["reply-to"].map(parseAddress)?.address,
                            subject: subject?.isEmpty == true ? nil : subject, date: date,
                            messageID: headers["message-id"]?.trimmingCharacters(in: CharacterSet(charactersIn: " <>")),
                            body: body)
    }

    // MARK: ヘッダ

    /// 最初の空行でヘッダと本文に分ける。空行が無い、または 1 行目がヘッダの形でなければ nil
    static func splitHeader(_ data: Data) -> (Data, Data)? {
        let bytes = [UInt8](data)
        var i = 0
        var lineStart = 0
        while i < bytes.count {
            if bytes[i] == 0x0A {
                let line = bytes[lineStart..<i]
                let isBlank = line.isEmpty || (line.count == 1 && line.first == 0x0D)
                if isBlank {
                    guard lineStart > 0 else { return nil }
                    return (Data(bytes[0..<lineStart]), Data(bytes[(i + 1)...]))
                }
                lineStart = i + 1
            }
            i += 1
        }
        return nil
    }

    /// 折り返しを戻し、名前を小文字にした辞書。同じ名前は最初の物
    static func parseHeaders(_ data: Data) -> [String: String] {
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? ""
        var out: [String: String] = [:]
        var name: String?
        var value = ""
        func flush() {
            if let n = name, out[n] == nil { out[n] = value.trimmingCharacters(in: .whitespaces) }
        }
        for raw in text.components(separatedBy: "\n") {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
            if let first = line.first, first == " " || first == "\t" {
                guard name != nil else { continue }
                value += " " + line.trimmingCharacters(in: .whitespaces)
                continue
            }
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon]
            guard !key.isEmpty, !key.contains(" ") else { continue }
            flush()
            name = key.lowercased()
            value = String(line[line.index(after: colon)...])
        }
        flush()
        return out
    }

    /// RFC 2047 の =?charset?B?…?= と =?charset?Q?…?=。並んだ符号化語の間の空白は消す
    public static func decodeWords(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        let pattern = #"=\?([^?\s]+)\?([BbQq])\?([^?]*)\?="#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = ""
        var cursor = 0
        var previousWasWord = false
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let gap = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            if !(previousWasWord && gap.allSatisfy(\.isWhitespace)) { out += gap }
            let charset = ns.substring(with: m.range(at: 1))
            let mode = ns.substring(with: m.range(at: 2)).uppercased()
            let payload = ns.substring(with: m.range(at: 3))
            let data = mode == "B" ? Data(base64Encoded: padded(payload), options: .ignoreUnknownCharacters)
                                   : quotedPrintable(Array(payload.replacingOccurrences(of: "_", with: " ").utf8))
            if let data, let decoded = decode(data, charset: charset) { out += decoded } else { out += ns.substring(with: m.range) }
            cursor = m.range.location + m.range.length
            previousWasWord = true
        }
        out += ns.substring(from: cursor)
        return out
    }

    static func padded(_ s: String) -> String {
        let t = s.filter { !$0.isWhitespace }
        return t + String(repeating: "=", count: (4 - t.count % 4) % 4)
    }

    /// 「"山田 太郎" <taro@example.jp>」「Taro <t@x>」「t@x」「t@x (Taro)」
    static func parseAddress(_ raw: String) -> (name: String?, address: String?) {
        let decoded = decodeWords(raw).trimmingCharacters(in: .whitespaces)
        if let lt = decoded.lastIndex(of: "<"), let gt = decoded.lastIndex(of: ">"), lt < gt {
            let address = String(decoded[decoded.index(after: lt)..<gt]).trimmingCharacters(in: .whitespaces)
            var name = String(decoded[..<lt]).trimmingCharacters(in: .whitespaces)
            name = name.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return (name.isEmpty ? nil : name, address.contains("@") ? address : nil)
        }
        if let open = decoded.firstIndex(of: "("), let close = decoded.lastIndex(of: ")"), open < close {
            let address = String(decoded[..<open]).trimmingCharacters(in: .whitespaces)
            let name = String(decoded[decoded.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
            return (name.isEmpty ? nil : name, address.contains("@") ? address : nil)
        }
        return (nil, decoded.contains("@") ? decoded : nil)
    }

    static func parseDate(_ raw: String) -> Date? {
        // 末尾の「(JST)」のような注記は外す
        var s = raw.trimmingCharacters(in: .whitespaces)
        if let paren = s.firstIndex(of: "(") { s = String(s[..<paren]).trimmingCharacters(in: .whitespaces) }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm Z"] {
            f.dateFormat = format
            if let d = f.date(from: s) { return d }
        }
        return nil
    }

    // MARK: 本文

    /// MIME の 1 部分。入れ子をたどって、読める文字を返す（text/plain を先に、無ければ HTML を文字にする）
    struct MIMEPart {
        let headers: [String: String]
        let body: Data

        var contentType: (type: String, params: [String: String]) {
            parseParams(headers["content-type"] ?? "text/plain")
        }

        var isAttachment: Bool {
            let disposition = (headers["content-disposition"] ?? "").lowercased()
            return disposition.hasPrefix("attachment")
        }

        func text() -> String? {
            let (type, params) = contentType
            if type.hasPrefix("multipart/") {
                guard let boundary = params["boundary"] else { return nil }
                let parts = EmailMessage.splitMultipart(body, boundary: boundary).compactMap { data -> MIMEPart? in
                    // 部分のヘッダが無い（いきなり本文）ときは、text/plain とみなす
                    if let (h, b) = EmailMessage.splitHeader(data) { return MIMEPart(headers: EmailMessage.parseHeaders(h), body: b) }
                    return MIMEPart(headers: [:], body: data)
                }.filter { !$0.isAttachment }
                // alternative は plain を先に。ほかは順に、最初に読めた物
                let plainFirst = parts.sorted { a, b in
                    (a.contentType.type == "text/plain" ? 0 : 1) < (b.contentType.type == "text/plain" ? 0 : 1)
                }
                for part in (type == "multipart/alternative" ? plainFirst : parts) {
                    if let t = part.text(), !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return t }
                }
                return nil
            }
            guard type.hasPrefix("text/") || type.isEmpty else { return nil }
            let encoding = (headers["content-transfer-encoding"] ?? "").lowercased().trimmingCharacters(in: .whitespaces)
            let raw: Data
            switch encoding {
            case "base64": raw = Data(base64Encoded: EmailMessage.padded(String(decoding: body, as: UTF8.self)), options: .ignoreUnknownCharacters) ?? body
            case "quoted-printable": raw = EmailMessage.quotedPrintable([UInt8](body)) ?? body
            default: raw = body
            }
            guard let decoded = EmailMessage.decode(raw, charset: params["charset"]) else { return nil }
            return type == "text/html" ? EmailMessage.htmlToText(decoded) : decoded
        }
    }

    /// 「text/plain; charset="ISO-2022-JP"; format=flowed」→ ("text/plain", ["charset": "ISO-2022-JP", …])
    static func parseParams(_ raw: String) -> (type: String, params: [String: String]) {
        var parts: [String] = []
        var current = ""
        var quoted = false
        for ch in raw {
            if ch == "\"" { quoted.toggle(); continue }
            if ch == ";", !quoted { parts.append(current); current = ""; continue }
            current.append(ch)
        }
        parts.append(current)
        let type = parts.first?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
        var params: [String: String] = [:]
        for p in parts.dropFirst() {
            guard let eq = p.firstIndex(of: "=") else { continue }
            let key = p[..<eq].trimmingCharacters(in: .whitespaces).lowercased()
            let value = p[p.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            params[key] = value
        }
        return (type, params)
    }

    /// 「--boundary」の行で分ける。前置きと「--boundary--」より後は捨てる
    static func splitMultipart(_ data: Data, boundary: String) -> [Data] {
        // 境界は ASCII。本文の文字コードに関わらず、バイトをそのまま保つため Latin-1 で扱う
        let latin = String(data: data, encoding: .isoLatin1) ?? String(decoding: data, as: UTF8.self)
        let delimiter = "--" + boundary
        var parts: [Data] = []
        var lines = latin.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        var current: [String]? = nil
        for raw in lines {
            let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
            if line == delimiter + "--" {
                if let c = current { parts.append(Data(c.joined(separator: "\n").utf8Latin1)) }
                current = nil
                break
            }
            if line == delimiter {
                if let c = current { parts.append(Data(c.joined(separator: "\n").utf8Latin1)) }
                current = []
                continue
            }
            current?.append(line)
        }
        if let c = current { parts.append(Data(c.joined(separator: "\n").utf8Latin1)) }
        return parts
    }

    /// quoted-printable。行末の「=」は折り返し（消す）、=XX はバイト
    static func quotedPrintable(_ bytes: [UInt8]) -> Data? {
        var out = Data()
        var i = 0
        func hex(_ b: UInt8) -> UInt8? {
            switch b {
            case 0x30...0x39: return b - 0x30
            case 0x41...0x46: return b - 0x41 + 10
            case 0x61...0x66: return b - 0x61 + 10
            default: return nil
            }
        }
        while i < bytes.count {
            let b = bytes[i]
            if b == 0x3D {   // =
                if i + 1 < bytes.count, bytes[i + 1] == 0x0A { i += 2; continue }
                if i + 2 < bytes.count, bytes[i + 1] == 0x0D, bytes[i + 2] == 0x0A { i += 3; continue }
                if i + 2 < bytes.count, let h = hex(bytes[i + 1]), let l = hex(bytes[i + 2]) {
                    out.append(h << 4 | l); i += 3; continue
                }
            }
            out.append(b)
            i += 1
        }
        return out
    }

    /// 文字コードの名前で文字にする。分からなければ UTF-8、だめなら Latin-1
    static func decode(_ data: Data, charset: String?) -> String? {
        if let name = charset?.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")), !name.isEmpty {
            let lower = name.lowercased()
            // Shift_JIS と書いてあっても、実際は CP932（機種依存文字が入る）ことが多い
            let ianaName = (lower == "shift_jis" || lower == "sjis" || lower == "x-sjis") ? "windows-31j" : name
            let cf = CFStringConvertIANACharSetNameToEncoding(ianaName as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let s = String(data: data, encoding: encoding) { return s }
            }
        }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1)
    }

    /// HTML を読める文字に。script と style は捨て、段落と改行は改行に、実体参照は文字に
    static func htmlToText(_ html: String) -> String {
        var s = html
        for tag in ["script", "style", "head"] {
            s = s.replacingOccurrences(of: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>", with: "", options: [.regularExpression, .caseInsensitive])
        }
        s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "</(p|div|li|tr|h[1-6]|blockquote)>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'"]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v, options: .caseInsensitive) }
        // 数値の実体参照 &#12354; と &#x3042;
        if let re = try? NSRegularExpression(pattern: "&#(x?)([0-9A-Fa-f]+);") {
            let ns = s as NSString
            var out = ""
            var cursor = 0
            for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                let isHex = m.range(at: 1).length > 0
                let digits = ns.substring(with: m.range(at: 2))
                if let code = UInt32(digits, radix: isHex ? 16 : 10), let scalar = Unicode.Scalar(code) { out.append(Character(scalar)) }
                cursor = m.range.location + m.range.length
            }
            out += ns.substring(from: cursor)
            s = out
        }
        // 空白だけの行を詰め、3 行以上の空行は 1 つに
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var compact: [String] = []
        for line in lines where !(line.isEmpty && compact.last?.isEmpty == true) { compact.append(line) }
        return compact.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 引用された過去のやり取りを落とす。「> 」で始まる行と、「On … wrote:」「…さんが書きました」「-----Original Message-----」から後
    static func stripQuotes(_ text: String) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var kept: [String] = []
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if isQuoteHeader(t) { break }
            if t.hasPrefix(">") { continue }
            kept.append(line)
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isQuoteHeader(_ t: String) -> Bool {
        if t.hasPrefix("-----Original Message-----") || t.hasPrefix("________________________________") { return true }
        if t.hasPrefix("-----元のメッセージ-----") || t.hasPrefix("--- Original Message ---") { return true }
        if t.hasPrefix("On "), t.hasSuffix("wrote:") { return true }
        if t.hasSuffix("さんが書きました:") || t.hasSuffix("さんが書きました：") || t.hasSuffix("さんは書きました:") || t.hasSuffix("が書きました：") || t.hasSuffix("が書きました:") { return true }
        // Gmail の日本語: 「2026年10月16日(木) 10:00 山田 太郎 <taro@example.jp>:」
        if (t.hasSuffix(">:") || t.hasSuffix(">：")), t.contains("@"), t.contains("年") || t.first?.isNumber == true { return true }
        return false
    }
}

private extension String {
    /// Latin-1 として読んだ文字列を、元のバイトに戻す
    var utf8Latin1: [UInt8] { unicodeScalars.map { UInt8(truncatingIfNeeded: $0.value) } }
}
