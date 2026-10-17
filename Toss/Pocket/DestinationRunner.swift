import AppKit
import TossCore
import UniformTypeIdentifiers

/// 行き先の実行。人が押してから動く。
enum DestinationRunner {
    enum Outcome {
        case done(String)
        case produced(Item, String)
        case updated(Item, String)
        case removed(String)
        case unavailable(String)

        var message: String {
            switch self {
            case .done(let m), .removed(let m), .unavailable(let m): return m
            case .produced(_, let m), .updated(_, let m): return m
            }
        }
    }

    @MainActor
    static func run(_ destination: Destination, on item: Item) async -> Outcome {
        switch destination.id {
        case "copy":
            let pb = NSPasteboard.general
            pb.clearContents()
            if let path = item.path {
                pb.writeObjects([URL(fileURLWithPath: path) as NSURL])
            } else {
                pb.setString(item.text ?? item.title, forType: .string)
            }
            return .done(String(localized: "コピーしました。⌘V で貼り付け"))
        case "airdrop":
            guard let path = item.path, let service = NSSharingService(named: .sendViaAirDrop) else { return .unavailable(String(localized: "AirDrop が使えない")) }
            service.perform(withItems: [URL(fileURLWithPath: path)])
            return .done(String(localized: "AirDrop を開きました"))
        case "reveal":
            guard let path = item.path else { return .unavailable(String(localized: "ファイルではない")) }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return .done(String(localized: "Finder で表示"))
        case "open":
            if let path = item.path {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
                return .done(String(localized: "開きました"))
            }
            if let s = item.text, let url = URL(string: s), url.scheme != nil {
                NSWorkspace.shared.open(url)
                return .done(String(localized: "ブラウザで開きました"))
            }
            return .unavailable(String(localized: "開ける物ではない"))
        case "reminder":
            let title = item.understanding?.title ?? item.title
            do { return .done(try await EventKitDestinations.addReminder(title: title, notes: item.text ?? item.extractedText, due: item.understanding?.dueDate ?? DateResolver.resolve(in: item.text ?? "")?.date)) }
            catch { return .unavailable(String(localized: "リマインダーに入れられませんでした。システム設定で許可を確認してください")) }
        case "calendar":
            guard let date = item.understanding?.dueDate ?? DateResolver.resolve(in: item.text ?? "")?.date else { return .unavailable(String(localized: "日時が読めていない")) }
            let title = item.understanding?.title ?? item.title
            let body = item.text ?? item.extractedText ?? ""
            let place = item.understanding?.facts.first { f in NextActions.placeLabels.contains { f.label.contains($0) } }?.value
            do { return .done(try await EventKitDestinations.addEvent(title: title, notes: body.isEmpty ? nil : body, start: date,
                                                                       timed: item.understanding?.dueDate == nil ? (DateResolver.resolve(in: body)?.hasTime ?? false) : (item.understanding?.dueIsTimed ?? false),
                                                                       minutes: DurationResolver.minutes(in: body), location: place)) }
            catch { return .unavailable(String(localized: "予定に入れられませんでした。システム設定で許可を確認してください")) }
        case "copyText":
            guard let text = item.extractedText else { return .unavailable(String(localized: "文字がない")) }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            return .done(String(localized: "文字をコピーしました（\(text.count) 文字）"))
        case "copyReply":
            guard let draft = item.understanding?.draft, !draft.isEmpty else { return .unavailable(String(localized: "返事の下書きがありません")) }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(draft, forType: .string)
            return .done(String(localized: "返事をコピーしました。⌘V で貼り付け"))
        case "replyMail":
            // メールのアプリで返事を開く。宛先、件名（Re:）、本文に下書き。送るのは人。通信はしない（mailto を開くだけ）
            guard let mail = item.mail, let draft = item.understanding?.draft, !draft.isEmpty,
                  let url = replyURL(to: mail, body: draft) else { return .unavailable(String(localized: "返事の下書きがありません")) }
            guard NSWorkspace.shared.open(url) else { return .unavailable(String(localized: "メールのアプリを開けませんでした")) }
            return .done(String(localized: "メールで返事を開きました。確かめて送ってください"))
        case "markDone":
            return .done(String(localized: "済みにしました"))
        case "remove":
            return .removed(String(localized: "消しました"))
        case "pin":
            var updated = item
            updated.pinned.toggle()
            return .updated(updated, updated.pinned ? String(localized: "ピン留めしました。過去に沈みません") : String(localized: "ピンを外しました"))
        case "zip":
            guard let path = item.path else { return .unavailable(String(localized: "ファイルではない")) }
            return await zip(path: path)
        case "jpeg":
            guard let path = item.path else { return .unavailable(String(localized: "画像ではない")) }
            return convertToJPEG(path: path)
        case "resize":
            guard let path = item.path else { return .unavailable(String(localized: "画像ではない")) }
            return resize(path: path, longEdge: 1600)
        case "translate":
            return .unavailable(String(localized: "翻訳は 1.1 で"))
        default:
            return .unavailable(String(localized: "未対応"))
        }
    }

    /// ditto で zip。隣に「名前.zip」を作り、書けなければダウンロードに。ポケットにも入れる。
    /// zip は大きな物だと時間がかかるので、画面を止めないよう ditto の終わりを待つだけにする。途中で失敗した書きかけは消す。
    @MainActor
    private static func zip(path: String) async -> Outcome {
        let src = URL(fileURLWithPath: path)
        let name = src.deletingPathExtension().lastPathComponent
        let beside = FileAccess.unique(src.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension("zip"))
        var dest = beside, inDownloads = false
        var ok = await runDitto(src, beside)
        if !ok {
            try? FileManager.default.removeItem(at: beside)   // unique で選んだ名前なので、消すのは書きかけだけ
            dest = FileAccess.unique(FileAccess.downloads.appendingPathComponent(name).appendingPathExtension("zip"))
            inDownloads = true
            ok = await runDitto(src, dest)
            if !ok { try? FileManager.default.removeItem(at: dest) }
        }
        guard ok, FileManager.default.fileExists(atPath: dest.path) else { return .unavailable(String(localized: "zip に失敗")) }
        return .produced(FileAccess.producedItem(at: dest), inDownloads ? String(localized: "ダウンロードに zip を作りました") : String(localized: "zip にしました"))
    }

    nonisolated static func runDitto(_ src: URL, _ dest: URL) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", src.path, dest.path]
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do { try process.run() } catch { continuation.resume(returning: false) }
        }
    }

    @MainActor
    private static func convertToJPEG(path: String) -> Outcome {
        let src = URL(fileURLWithPath: path)
        guard let image = NSImage(contentsOf: src), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .unavailable(String(localized: "読めない画像")) }
        guard let written = FileAccess.write(near: src, name: src.deletingPathExtension().lastPathComponent, ext: "jpg", { write(cg, to: $0, type: .jpeg) }) else {
            return .unavailable(String(localized: "書き出しに失敗"))
        }
        return .produced(FileAccess.producedItem(at: written.url), written.inDownloads ? String(localized: "ダウンロードに JPG を作りました") : String(localized: "JPG にしました"))
    }

    @MainActor
    private static func resize(path: String, longEdge: CGFloat) -> Outcome {
        let src = URL(fileURLWithPath: path)
        guard let image = NSImage(contentsOf: src), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .unavailable(String(localized: "読めない画像")) }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let scale = min(1, longEdge / max(w, h))
        let size = CGSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .unavailable(String(localized: "変換に失敗")) }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(origin: .zero, size: size))
        guard let out = ctx.makeImage() else { return .unavailable(String(localized: "変換に失敗")) }
        let name = src.deletingPathExtension().lastPathComponent + "-\(Int(size.width))"
        guard let written = FileAccess.write(near: src, name: name, ext: "jpg", { write(out, to: $0, type: .jpeg) }) else {
            return .unavailable(String(localized: "書き出しに失敗"))
        }
        let edge = Int(max(size.width, size.height))
        return .produced(FileAccess.producedItem(at: written.url), written.inDownloads ? String(localized: "ダウンロードに長辺 \(edge) px を作りました") : String(localized: "長辺 \(edge) px にしました"))
    }

    private static func write(_ image: CGImage, to url: URL, type: UTType) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    /// mailto:宛先?subject=Re: 件名&body=下書き
    static func replyURL(to mail: Item.MailInfo, body: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        // 宛先がいくつもあれば全部（Reply-To）。空白は詰める
        c.path = mail.address.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ",")
        var items: [URLQueryItem] = []
        if let subject = mail.subject, !subject.isEmpty {
            items.append(URLQueryItem(name: "subject", value: subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"))
        }
        items.append(URLQueryItem(name: "body", value: body))
        // 元のメッセージにつなぐ（RFC 6068 のヘッダ。読むかどうかはメールのアプリ次第）
        if let id = mail.messageID, !id.isEmpty {
            items.append(URLQueryItem(name: "In-Reply-To", value: "<\(id)>"))
            items.append(URLQueryItem(name: "References", value: "<\(id)>"))
        }
        c.queryItems = items
        // + はメールのアプリが空白と読むことがあるので、そのまま %2B に
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }
}
