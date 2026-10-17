import Foundation

/// メール 1 通（Mail の一覧から引いて出てくる .eml）。差出人、件名、日付と、読める本文だけ。
/// ヘッダの折り返し、RFC 2047 の符号化（=?ISO-2022-JP?B?…?=、文字の途中で分かれた語もつなぐ）、MIME の入れ子、
/// quoted-printable と base64、format=flowed、日本語の文字コード（ISO-2022-JP と Windows の拡張、Shift_JIS、EUC-JP）を解く。
/// 添付は読まない（転送で添付されたメール message/rfc822 は読む）。引用された過去のやり取りは落とす。
public struct EmailMessage: Sendable, Equatable {
    public var fromName: String?
    public var fromAddress: String?
    /// Reply-To の宛先。いくつもあれば「, 」でつなぐ
    public var replyTo: String?
    public var subject: String?
    public var date: Date?
    public var messageID: String?
    public var body: String

    /// 返事の宛先。Reply-To があればそれ
    public var replyAddress: String? { replyTo ?? fromAddress }

    /// 本文は先頭のこれだけ（読むのは先頭なので足りる）
    public static let bodyLimit = 8000
    /// 入れ子の深さと、HTML を文字にする前の大きさの上限（作り込まれたメールで止まらないように）
    static let maxDepth = 8
    static let maxHTMLBytes = 512 * 1024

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
    public static func parse(_ data: Data) -> EmailMessage? { parse(data, depth: 0) }

    static func parse(_ data: Data, depth: Int) -> EmailMessage? {
        guard let (headerData, bodyData) = splitHeader(data) else { return nil }
        let headers = parseHeaders(headerData)
        guard !headers.isEmpty else { return nil }
        let from = headers["from"].flatMap { parseAddressList($0).first }
        let subject = headers["subject"].map(decodeWords).map { $0.trimmingCharacters(in: .whitespaces) }
        let date = headers["date"].flatMap(parseDate)
        guard from != nil || subject != nil || date != nil else { return nil }
        let text = MIMEPart(headers: headers, body: bodyData, depth: depth).text() ?? ""
        let forward = subject.map(isForwardSubject) ?? false
        let body = String(stripQuotes(text, keepForwarded: forward).prefix(bodyLimit))
        let replyTo = headers["reply-to"].map { parseAddressList($0).compactMap(\.address) }.flatMap { $0.isEmpty ? nil : $0.joined(separator: ", ") }
        return EmailMessage(fromName: from?.name, fromAddress: from?.address, replyTo: replyTo,
                            subject: subject?.isEmpty == true ? nil : subject, date: date,
                            messageID: headers["message-id"]?.trimmingCharacters(in: CharacterSet(charactersIn: " <>")),
                            body: body)
    }

    /// 「FW:」「Fwd:」「転送:」で始まる件名
    static func isForwardSubject(_ subject: String) -> Bool {
        let s = subject.lowercased().trimmingCharacters(in: .whitespaces)
        return s.hasPrefix("fw:") || s.hasPrefix("fwd:") || s.hasPrefix("転送") || s.hasPrefix("fw：") || s.hasPrefix("fwd：")
    }

    // MARK: ヘッダ

    /// 最初の空行でヘッダと本文に分ける。空行が無い、または 1 行目がヘッダの形でなければ nil
    static func splitHeader(_ data: Data) -> (Data, Data)? {
        var lineStart = data.startIndex
        var i = data.startIndex
        while i < data.endIndex {
            if data[i] == 0x0A {
                let length = i - lineStart
                let isBlank = length == 0 || (length == 1 && data[lineStart] == 0x0D)
                if isBlank {
                    guard lineStart > data.startIndex else { return nil }
                    return (Data(data[data.startIndex..<lineStart]), Data(data[(i + 1)...]))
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

    /// RFC 2047 の =?charset?B?…?= と =?charset?Q?…?=。並んだ符号化語の間の空白は消し、
    /// 同じ文字コードの語はバイトをつないでから文字にする（文字の途中で分かれた語が化けないように）
    public static func decodeWords(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        let pattern = #"=\?([^?\s]+)\?([BbQq])\?([^?]*)\?="#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return s }
        let ns = s as NSString
        var out = ""
        var cursor = 0
        var pending = Data()
        var pendingCharset: String?
        func flushPending() {
            guard let charset = pendingCharset else { return }
            out += decode(pending, charset: charset) ?? ""
            pending = Data()
            pendingCharset = nil
        }
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let gap = ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let charset = ns.substring(with: m.range(at: 1))
            let mode = ns.substring(with: m.range(at: 2)).uppercased()
            let payload = ns.substring(with: m.range(at: 3))
            let bytes = mode == "B" ? Data(base64Encoded: padded(payload), options: .ignoreUnknownCharacters)
                                    : quotedPrintable(Array(payload.replacingOccurrences(of: "_", with: " ").utf8))
            let adjacent = pendingCharset != nil && gap.allSatisfy(\.isWhitespace)
            if adjacent, pendingCharset?.lowercased() == charset.lowercased(), let bytes {
                pending.append(bytes)
            } else {
                flushPending()
                if !adjacent { out += gap }
                if let bytes { pending = bytes; pendingCharset = charset } else { out += ns.substring(with: m.range) }
            }
            cursor = m.range.location + m.range.length
        }
        flushPending()
        out += ns.substring(from: cursor)
        return out
    }

    static func padded(_ s: String) -> String {
        let t = s.filter { !$0.isWhitespace }
        return t + String(repeating: "=", count: (4 - t.count % 4) % 4)
    }

    /// 「"山田 太郎" <taro@example.jp>」「Taro <t@x>」「t@x」「t@x (Taro)」の 1 つ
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

    /// 「, 」で並んだ宛先。引用符と < > の中のカンマでは分けない
    static func parseAddressList(_ raw: String) -> [(name: String?, address: String?)] {
        var parts: [String] = []
        var current = ""
        var quoted = false
        var angle = 0
        for ch in raw {
            switch ch {
            case "\"": quoted.toggle()
            case "<" where !quoted: angle += 1
            case ">" where !quoted: angle = max(0, angle - 1)
            case "," where !quoted && angle == 0:
                parts.append(current); current = ""; continue
            default: break
            }
            current.append(ch)
        }
        parts.append(current)
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map(parseAddress)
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

    /// MIME の 1 部分。入れ子をたどって、読める文字を返す
    struct MIMEPart {
        let headers: [String: String]
        let body: Data
        let depth: Int

        var contentType: (type: String, params: [String: String]) {
            parseParams(headers["content-type"] ?? "text/plain")
        }

        var isAttachment: Bool {
            (headers["content-disposition"] ?? "").lowercased().trimmingCharacters(in: .whitespaces).hasPrefix("attachment")
        }

        func text() -> String? {
            guard depth < EmailMessage.maxDepth else { return nil }
            let (type, params) = contentType
            if type.hasPrefix("multipart/") {
                guard let boundary = params["boundary"] else { return nil }
                let parts = EmailMessage.splitMultipart(body, boundary: boundary).map { data -> MIMEPart in
                    // 部分のヘッダが無い（いきなり本文）ときは、text/plain とみなす
                    if let (h, b) = EmailMessage.splitHeader(data) { return MIMEPart(headers: EmailMessage.parseHeaders(h), body: b, depth: depth + 1) }
                    return MIMEPart(headers: [:], body: data, depth: depth + 1)
                }
                if type == "multipart/alternative" {
                    // 同じ中身の言い換え。plain を先に、無ければ HTML
                    let ordered = parts.sorted { ($0.contentType.type == "text/plain" ? 0 : 1) < ($1.contentType.type == "text/plain" ? 0 : 1) }
                    for part in ordered where !part.isAttachment {
                        if let t = part.text(), !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return t }
                    }
                    return nil
                }
                // mixed と related: 添付でない文の部分を順につなぐ（添付の画像のあとに続く文も読む）
                let texts = parts.filter { !$0.isAttachment || $0.contentType.type == "message/rfc822" }
                    .compactMap { $0.text() }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                return texts.isEmpty ? nil : texts.joined(separator: "\n\n")
            }
            if type == "message/rfc822" {
                // 添付で転送されたメール。差出人と本文を読む
                guard let inner = EmailMessage.parse(decodedBody(), depth: depth + 1) else { return nil }
                let sender = inner.fromName ?? inner.fromAddress
                return ([sender.map { "From: \($0)" }, inner.subject.map { "Subject: \($0)" }].compactMap { $0 } + [inner.body]).joined(separator: "\n")
            }
            guard (type.hasPrefix("text/") || type.isEmpty), !isAttachment else { return nil }
            var raw = decodedBody()
            if type == "text/html", raw.count > EmailMessage.maxHTMLBytes { raw = raw.prefix(EmailMessage.maxHTMLBytes) }
            guard var decoded = EmailMessage.decode(raw, charset: params["charset"]) else { return nil }
            if params["format"]?.lowercased() == "flowed" {
                decoded = EmailMessage.unflow(decoded, deleteSpace: params["delsp"]?.lowercased() == "yes")
            }
            return type == "text/html" ? EmailMessage.htmlToText(decoded) : decoded
        }

        func decodedBody() -> Data {
            switch (headers["content-transfer-encoding"] ?? "").lowercased().trimmingCharacters(in: .whitespaces) {
            case "base64": return Data(base64Encoded: EmailMessage.padded(String(decoding: body, as: UTF8.self)), options: .ignoreUnknownCharacters) ?? body
            case "quoted-printable": return EmailMessage.quotedPrintable([UInt8](body)) ?? body
            default: return body
            }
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

    /// 「--boundary」の行で分ける（バイトのまま。添付が大きくても文字にしない）。前置きと「--boundary--」より後は捨てる。
    /// 境界の行の末尾の空白は許す。閉じの境界が無ければ、最後の部分は終わりまで
    static func splitMultipart(_ data: Data, boundary: String) -> [Data] {
        let delimiter = Data(("--" + boundary).utf8)
        var parts: [Data] = []
        var searchFrom = data.startIndex
        var partStart: Data.Index?
        while searchFrom < data.endIndex, let r = data.range(of: delimiter, in: searchFrom..<data.endIndex) {
            let atLineStart = r.lowerBound == data.startIndex || data[r.lowerBound - 1] == 0x0A
            var lineEnd = r.upperBound
            while lineEnd < data.endIndex, data[lineEnd] != 0x0A { lineEnd += 1 }
            let rest = data[r.upperBound..<lineEnd]
            let isClose = rest.starts(with: [0x2D, 0x2D])
            let restIsBlank = rest.allSatisfy { $0 == 0x20 || $0 == 0x09 || $0 == 0x0D }
            guard atLineStart, isClose || restIsBlank else { searchFrom = r.upperBound; continue }
            if let start = partStart {
                var end = r.lowerBound
                if end > start, data[end - 1] == 0x0A { end -= 1 }
                if end > start, data[end - 1] == 0x0D { end -= 1 }
                parts.append(Data(data[start..<end]))
            }
            if isClose { return parts }
            partStart = lineEnd < data.endIndex ? lineEnd + 1 : data.endIndex
            searchFrom = partStart ?? data.endIndex
        }
        if let start = partStart, start < data.endIndex { parts.append(Data(data[start...])) }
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

    /// format=flowed（RFC 3676）。行末の空白は折り返しなので、次の行とつなぐ。delsp=yes ならその空白も消す
    static func unflow(_ text: String, deleteSpace: Bool) -> String {
        var out: [String] = []
        var current = ""
        var continuing = false
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            var line = raw
            if line.hasPrefix(" ") { line.removeFirst() }   // 詰め物の空白
            let soft = line.hasSuffix(" ") && line != "-- "
            if soft, deleteSpace { line.removeLast() }
            current = continuing ? current + line : line
            continuing = soft
            if !soft { out.append(current); current = "" }
        }
        if continuing { out.append(current) }
        return out.joined(separator: "\n")
    }

    /// 文字コードの名前で文字にする。ISO-2022-JP は Windows の拡張（㈱ ① № ℡）も読める版で。
    /// 分からなければ UTF-8、だめなら Latin-1。ただし ISO-2022-JP の文（ESC $ B を含む）は UTF-8 に落とさず、読める行だけ残す
    static func decode(_ data: Data, charset: String?) -> String? {
        let name = charset?.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased() ?? ""
        let iso2022 = ["iso-2022-jp", "csiso2022jp", "iso-2022-jp-ms", "cp50220", "cp50221", "cp50222", "iso-2022-jp-1", "iso-2022-jp-2", "iso-2022-jp-3"]
        if iso2022.contains(name) || (name.isEmpty && looksLikeISO2022JP(data)) {
            return decodeISO2022JP(data)
        }
        if !name.isEmpty {
            // Shift_JIS と書いてあっても、実際は CP932（機種依存文字が入る）ことが多い
            let ianaName = (name == "shift_jis" || name == "sjis" || name == "x-sjis" || name == "shift-jis") ? "windows-31j" : name
            let cf = CFStringConvertIANACharSetNameToEncoding(ianaName as CFString)
            if cf != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
                if let s = String(data: data, encoding: encoding) { return s }
            }
        }
        if looksLikeISO2022JP(data) { return decodeISO2022JP(data) }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1)
    }

    static func looksLikeISO2022JP(_ data: Data) -> Bool {
        data.range(of: Data([0x1B, 0x24, 0x42])) != nil || data.range(of: Data([0x1B, 0x24, 0x40])) != nil
    }

    /// ISO-2022-JP-2 で読む（NEC の特殊文字と IBM 拡張も読める）。だめなら行ごとに読み、読めない行は落とす
    static func decodeISO2022JP(_ data: Data) -> String? {
        let jp2 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.ISO_2022_JP_2.rawValue)))
        let jp = String.Encoding.iso2022JP
        for encoding in [jp2, jp] {
            if let s = String(data: data, encoding: encoding) { return s }
        }
        // 行ごと（ISO-2022-JP は行の終わりで ASCII に戻る決まり）
        var lines: [String] = []
        var start = data.startIndex
        for i in data.indices where data[i] == 0x0A {
            let line = Data(data[start..<i])
            if let s = String(data: line, encoding: jp2) ?? String(data: line, encoding: jp) { lines.append(s) }
            start = i + 1
        }
        if start < data.endIndex, let s = String(data: Data(data[start...]), encoding: jp2) { lines.append(s) }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    /// HTML を読める文字に。script と style は捨て、段落と改行は改行に、実体参照は 1 回の走査で文字に
    static func htmlToText(_ html: String) -> String {
        var s = html
        for tag in ["script", "style", "head"] {
            s = s.replacingOccurrences(of: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)>", with: "", options: [.regularExpression, .caseInsensitive])
        }
        s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "</(p|div|li|tr|h[1-6]|blockquote)>", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = decodeEntities(s)
        // 空白だけの行を詰め、続く空行は 1 つに
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var compact: [String] = []
        for line in lines where !(line.isEmpty && compact.last?.isEmpty == true) { compact.append(line) }
        return compact.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "copy": "©", "reg": "®", "trade": "™",
        "hellip": "…", "mdash": "—", "ndash": "–", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "yen": "¥",
        "euro": "€", "pound": "£", "times": "×", "divide": "÷", "middot": "·", "bull": "•", "laquo": "«", "raquo": "»",
    ]

    /// &amp; &#12354; &#x3042; を左から 1 回だけ置き換える（&amp;lt; を < にしない）
    static func decodeEntities(_ s: String) -> String {
        guard s.contains("&"), let re = try? NSRegularExpression(pattern: "&(#[xX]?[0-9A-Fa-f]+|[A-Za-z]+);") else { return s }
        let ns = s as NSString
        var out = ""
        var cursor = 0
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            let body = ns.substring(with: m.range(at: 1))
            var replacement: String?
            if body.hasPrefix("#") {
                let digits = body.dropFirst()
                let isHex = digits.first == "x" || digits.first == "X"
                if let code = UInt32(isHex ? String(digits.dropFirst()) : String(digits), radix: isHex ? 16 : 10),
                   let scalar = Unicode.Scalar(code) { replacement = String(Character(scalar)) }
            } else {
                replacement = namedEntities[body.lowercased()]
            }
            out += replacement ?? ns.substring(with: m.range)
            cursor = m.range.location + m.range.length
        }
        out += ns.substring(from: cursor)
        return out
    }

    // MARK: 引用

    /// 引用された過去のやり取りを落とす。「> 」で始まる行と、返事の見出し（On … wrote:、…が書きました、Outlook の見出しの塊）から後。
    /// ただし、見出しより上に何も無いとき（コメント無しの転送）と、転送の件名のときは切らず、見出しの行だけを落として中身を残す
    static func stripQuotes(_ text: String, keepForwarded: Bool = false) -> String {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var kept: [String] = []
        var i = 0
        while i < lines.count {
            let t = lines[i].trimmingCharacters(in: .whitespaces)
            let next = (i + 1 < lines.count) ? lines[i + 1].trimmingCharacters(in: .whitespaces) : ""
            if let span = quoteHeaderSpan(lines, at: i) {
                let hasContent = kept.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if hasContent && !keepForwarded { break }
                // 転送: 見出しの行だけ飛ばして、中身は読む
                i += span
                continue
            }
            // Gmail の折り返した見出し:「On … <a@b.com>」の次の行が「wrote:」
            if (t.hasSuffix(">") || t.hasSuffix(">,")) && t.contains("@") && (next == "wrote:" || next.hasSuffix("書きました:") || next.hasSuffix("書きました：")) {
                let hasContent = kept.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if hasContent && !keepForwarded { break }
                i += 2
                continue
            }
            if t.hasPrefix(">") { i += 1; continue }
            kept.append(lines[i])
            i += 1
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// i 行目が返事や転送の見出しなら、その見出しの行数。違えば nil
    static func quoteHeaderSpan(_ lines: [String], at i: Int) -> Int? {
        let t = lines[i].trimmingCharacters(in: .whitespaces)
        func nextNonEmpty(after k: Int) -> (Int, String)? {
            var j = k + 1
            while j < lines.count {
                let s = lines[j].trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { return (j, s) }
                j += 1
            }
            return nil
        }
        // 区切りの線（Outlook）と「元のメッセージ」: 次の行が差出人で始まるときだけ
        if t.hasPrefix("________________________________") || t.hasPrefix("-----Original Message-----") || t.hasPrefix("-----元のメッセージ-----")
            || t.hasPrefix("--- Original Message ---") || t.hasPrefix("---------- Forwarded message") || t.hasPrefix("-------- 転送されたメッセージ") {
            if let (j, s) = nextNonEmpty(after: i), headerKey(s) != nil { return (j - i) + headerBlockLength(lines, from: j) }
            return t.hasPrefix("________________________________") ? nil : 1
        }
        // 「On Thu, Oct 15, 2026 at 9:00 AM Mark <m@x> wrote:」日付か宛先がある物だけ
        if t.hasPrefix("On "), t.hasSuffix("wrote:"), t.contains("@") || t.contains(where: \.isNumber) { return 1 }
        // 「2026年10月16日(金) 10:00 山田 <t@x>:」「…さんが書きました:」日付か宛先がある物だけ
        if t.hasSuffix("書きました:") || t.hasSuffix("書きました：") || t.hasSuffix(">:") || t.hasSuffix(">："),
           t.contains("@") || t.contains(where: \.isNumber) { return 1 }
        // Outlook の見出しの塊（区切り線なし）: 差出人の行のすぐあとに、送信日時か宛先か件名の行が続く
        if headerKey(t) == "from", headerBlockLength(lines, from: i) >= 2 { return headerBlockLength(lines, from: i) }
        return nil
    }

    /// 見出しの行の種類（差出人、日時、宛先、件名）。違えば nil
    static func headerKey(_ line: String) -> String? {
        let keys: [(String, [String])] = [
            ("from", ["From:", "差出人:", "差出人：", "送信者:", "送信者："]),
            ("date", ["Sent:", "Date:", "送信日時:", "送信日時：", "日付:", "日付："]),
            ("to", ["To:", "Cc:", "宛先:", "宛先：", "CC:"]),
            ("subject", ["Subject:", "件名:", "件名："]),
        ]
        for (key, prefixes) in keys where prefixes.contains(where: { line.hasPrefix($0) }) { return key }
        return nil
    }

    /// from 行から続く見出しの行の数（差出人、日時、宛先、件名が 2 つ以上並ぶときだけ意味がある）
    static func headerBlockLength(_ lines: [String], from start: Int) -> Int {
        var j = start
        while j < lines.count, headerKey(lines[j].trimmingCharacters(in: .whitespaces)) != nil { j += 1 }
        return j - start
    }
}
