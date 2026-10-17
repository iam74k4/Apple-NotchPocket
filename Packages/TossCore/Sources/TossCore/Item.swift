import Foundation

/// 投げられた物の種類。画像はファイルの一種だが、行き先が違うので分ける。
public enum ItemKind: String, Codable, Sendable, CaseIterable {
    case text, file, image, url
}

/// ポケットの 1 項目。ファイルは実体を動かさず、パスとブックマークを持つ。
public struct Item: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var kind: ItemKind
    /// 1 行で切った見出し。ファイルは名前、テキストは先頭 40 文字。
    public var title: String
    public var text: String?
    public var path: String?
    public var byteCount: Int64?
    public var createdAt: Date
    public var pinned: Bool
    /// モデルが読んだ結果。読む前と非対応機では nil。
    public var understanding: Understanding?
    /// 翻訳した文。翻訳していなければ nil。
    public var translated: String?
    /// ファイルや画像から取り出した文字（PDF の本文、OCR の結果）。なければ nil。
    public var extractedText: String?
    /// ファイルのブックマーク。動かしても名前を変えても追える。サンドボックスでは許可も封じる。古い保存にはない。
    public var bookmark: Data?
    /// 「やること」を片付けた日時。片付けた物は「やること」に出ない（「すべて」には残る）。
    public var doneAt: Date?
    /// メール（Mail から引いた .eml）から来た物の差出人と件名。返事を Mail で開くのに使う。古い保存とメール以外は nil
    public var mail: MailInfo?

    public init(id: UUID = UUID(), kind: ItemKind, title: String, text: String? = nil, path: String? = nil,
                byteCount: Int64? = nil, createdAt: Date = Date(), pinned: Bool = false, understanding: Understanding? = nil) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.path = path
        self.byteCount = byteCount
        self.createdAt = createdAt
        self.pinned = pinned
        self.understanding = understanding
    }

    /// メールの差出人と件名
    public struct MailInfo: Codable, Sendable, Equatable {
        public var name: String?
        /// 返す宛先。いくつもあれば「, 」でつなぐ
        public var address: String
        public var subject: String?
        /// 送られた日時。「明日まで」のような相対の期限は、投げた日ではなくこの日から数える
        public var date: Date?
        /// 返事をスレッドにつなぐため（In-Reply-To）
        public var messageID: String?

        public init(name: String? = nil, address: String, subject: String? = nil, date: Date? = nil, messageID: String? = nil) {
            self.name = name
            self.address = address
            self.subject = subject
            self.date = date
            self.messageID = messageID
        }
    }

    public static let imageExtensions: Set<String> = ["heic", "heif", "png", "jpg", "jpeg", "gif", "tiff", "tif", "webp", "bmp"]

    /// テキストを投げたとき。空白だけなら nil。
    public static func text(_ string: String, now: Date = Date()) -> Item? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let firstLine = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? trimmed
        let title = firstLine.count > 40 ? String(firstLine.prefix(40)) + "…" : firstLine
        return Item(kind: .text, title: title, text: trimmed, createdAt: now)
    }

    /// コピーした文が 1 つの URL だけなら、それを返す（⌃⌥T やサービスで来た文をリンクとして扱う）。
    public static func urlInText(_ string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: { $0.isWhitespace }), let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme), url.host != nil else { return nil }
        return url
    }

    /// メール（.eml）を投げたとき。文の物にする（依頼なら返事の下書きが付く）。読む文の頭に差出人と件名を置く
    /// （下書きを相手の名前で始めるため）。見出しは件名。返事の宛先と件名を覚えて、メールで返信できるようにする
    public static func mail(_ message: EmailMessage, now: Date = Date()) -> Item? {
        let sender = message.fromName ?? message.fromAddress
        let header = [sender.map { "From: \($0)" }, message.subject.map { "Subject: \($0)" }].compactMap { $0 }
        let body = message.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty || message.subject != nil else { return nil }
        guard var item = Item.text((header + ["", body]).joined(separator: "\n"), now: now) else { return nil }
        if let subject = message.subject, !subject.isEmpty {
            item.title = subject.count > 40 ? String(subject.prefix(40)) + "…" : subject
        }
        if let address = message.replyAddress {
            item.mail = MailInfo(name: message.fromName, address: address, subject: message.subject, date: message.date, messageID: message.messageID)
        }
        return item
    }

    /// URL を投げたとき（ブラウザのアドレスなど）。
    public static func url(_ url: URL, now: Date = Date()) -> Item {
        Item(kind: .url, title: url.host ?? url.absoluteString, text: url.absoluteString, createdAt: now)
    }

    /// ファイルを投げたとき。拡張子で画像かどうかを決める。
    public static func file(path: String, byteCount: Int64? = nil, now: Date = Date()) -> Item {
        let name = (path as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()
        let kind: ItemKind = imageExtensions.contains(ext) ? .image : .file
        return Item(kind: kind, title: name, path: path, byteCount: byteCount, createdAt: now)
    }

    /// 行の下に出す補足。「PDF · 2.3 MB」「テキスト · 42 文字」。
    public var subtitle: String {
        switch kind {
        case .text:
            return "テキスト · \((text ?? "").count) 文字"
        case .url:
            return "URL"
        case .file, .image:
            let ext = ((path ?? title) as NSString).pathExtension.uppercased()
            let size = byteCount.map { Self.format(bytes: $0) }
            return [ext.isEmpty ? (kind == .image ? "画像" : "ファイル") : ext, size].compactMap { $0 }.joined(separator: " · ")
        }
    }

    static func format(bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }
}
