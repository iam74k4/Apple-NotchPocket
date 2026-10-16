import Foundation

/// 行き先。受け取れる種類、名前、id。実行はアプリ側（DestinationRunner）。
public struct Destination: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let name: String
    public let accepts: Set<ItemKind>

    public init(id: String, name: String, accepts: Set<ItemKind>) {
        self.id = id
        self.name = name
        self.accepts = accepts
    }
}

/// 1.0 の行き先と、固定の並び順。
public enum Destinations {
    public static let copy = Destination(id: "copy", name: "コピー", accepts: [.text, .url, .file, .image])
    public static let airdrop = Destination(id: "airdrop", name: "AirDrop", accepts: [.file, .image])
    public static let imageToJPEG = Destination(id: "jpeg", name: "JPG に", accepts: [.image])
    public static let imageResize = Destination(id: "resize", name: "リサイズ", accepts: [.image])
    public static let zip = Destination(id: "zip", name: "zip", accepts: [.file, .image])
    public static let translate = Destination(id: "translate", name: "翻訳", accepts: [.text, .url])
    public static let reveal = Destination(id: "reveal", name: "Finder", accepts: [.file, .image])
    /// リンクはブラウザで、ファイルは既定のアプリで開く。
    public static let open = Destination(id: "open", name: "開く", accepts: [.url, .file, .image])
    public static let remove = Destination(id: "remove", name: "消す", accepts: [.text, .url, .file, .image])
    public static let pin = Destination(id: "pin", name: "ピン留め", accepts: [.text, .url, .file, .image])
    /// 取り出した文字をコピーする。文字が取り出せたファイルと画像にだけ出る。
    public static let copyText = Destination(id: "copyText", name: "文字をコピー", accepts: [.file, .image])
    /// 返事の下書きをコピーする（依頼の「やること」の主ボタン）。
    public static let copyReply = Destination(id: "copyReply", name: "返事をコピー", accepts: [.text, .url, .file, .image])
    /// 返事をメールのアプリで開く（宛先、件名 Re:、本文に下書き）。メールから来た依頼の主ボタン。
    public static let replyMail = Destination(id: "replyMail", name: "メールで返信", accepts: [.text, .url, .file, .image])
    /// 何もせず片付ける（「やること」から外す）。
    public static let markDone = Destination(id: "markDone", name: "済み", accepts: [.text, .url, .file, .image])
    /// 期限が読めたときだけ出る。
    public static let reminder = Destination(id: "reminder", name: "リマインダー", accepts: [.text, .url, .file, .image])
    public static let calendar = Destination(id: "calendar", name: "予定に入れる", accepts: [.text, .url, .file, .image])

    public static let all: [Destination] = [copy, airdrop, imageToJPEG, imageResize, zip, translate, reveal, open, pin, remove, copyText, reminder, calendar, copyReply, replyMail, markDone]

    /// 見えるのは 3 つまで。残りは「その他」。
    public static let visibleLimit = 3

    /// 種類ごとの固定の順。同じ物を投げたら毎回同じ順で出す。
    public static func order(for kind: ItemKind) -> [Destination] {
        switch kind {
        case .text: return [copy, translate, pin, remove]
        case .url: return [open, copy, translate, pin, remove]
        case .file: return [airdrop, zip, open, reveal, copy, pin, remove]
        case .image: return [imageToJPEG, imageResize, airdrop, zip, open, reveal, copy, pin, remove]
        }
    }

    /// 固定の順に、モデルの提案があれば先頭へ。文字が取り出せた画像は「文字をコピー」が先頭、ファイルは 2 番目。見える分と「その他」に分ける。
    public static func split(for kind: ItemKind, suggested: String? = nil, hasText: Bool = false, hasDue: Bool = false) -> (visible: [Destination], more: [Destination]) {
        var list = order(for: kind)
        if hasText, kind == .image { list.insert(copyText, at: 0) }
        if hasText, kind == .file { list.insert(copyText, at: 1) }
        var suggested = suggested
        if hasDue {
            let weak = suggested == nil || suggested == copy.id
            list.insert(contentsOf: [reminder, calendar], at: weak ? 0 : 1)
            if weak { suggested = nil }
        }
        if let suggested, let i = list.firstIndex(where: { $0.id == suggested }), i > 0 {
            let d = list.remove(at: i)
            list.insert(d, at: 0)
        }
        return (Array(list.prefix(visibleLimit)), Array(list.dropFirst(visibleLimit)))
    }

    /// 行の「…」と右クリックのメニュー。3 群を返し、アプリが区切り線を挟む。空の群は返さない。
    /// 1 群: 固定の順の行き先から、主ボタン・翻訳・ピン留め・消すを除いた物。
    /// 2 群: 翻訳（テキストとリンクで、主ボタンが訳でないとき）、ピン留め、済みにする（やることのときだけ）。
    /// 3 群: 消す。
    public static func menu(for item: Item, primary: Destination, isAction: Bool) -> [[Destination]] {
        let split = split(for: item.kind, suggested: item.understanding?.suggestedDestination,
                          hasText: item.extractedText != nil,
                          hasDue: item.doneAt == nil && item.understanding?.dueDate != nil)
        let skip: Set<String> = [primary.id, translate.id, pin.id, remove.id]
        var seen = Set<String>()
        var first = (split.visible + split.more).filter { !skip.contains($0.id) && seen.insert($0.id).inserted }
        // メールで返信が主ボタンなら、返事をコピーはメニューの先頭に（ほかのアプリに貼りたいとき）
        if isAction, primary == replyMail { first.insert(copyReply, at: 0) }
        var second: [Destination] = []
        if item.kind == .text || item.kind == .url, primary != translate { second.append(translate) }
        second.append(pin)
        if isAction { second.append(markDone) }
        return [first, second, [remove]].filter { !$0.isEmpty }
    }

    public static func destination(id: String) -> Destination? {
        all.first { $0.id == id }
    }
}
