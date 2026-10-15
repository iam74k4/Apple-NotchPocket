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
            return .done("コピーしました。⌘V で貼り付け")
        case "airdrop":
            guard let path = item.path, let service = NSSharingService(named: .sendViaAirDrop) else { return .unavailable("AirDrop が使えない") }
            service.perform(withItems: [URL(fileURLWithPath: path)])
            return .done("AirDrop を開きました")
        case "reveal":
            guard let path = item.path else { return .unavailable("ファイルではない") }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return .done("Finder で表示")
        case "open":
            if let path = item.path {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
                return .done("開きました")
            }
            if let s = item.text, let url = URL(string: s), url.scheme != nil {
                NSWorkspace.shared.open(url)
                return .done("ブラウザで開きました")
            }
            return .unavailable("開ける物ではない")
        case "reminder":
            let title = item.understanding?.title ?? item.title
            do { return .done(try await EventKitDestinations.addReminder(title: title, notes: item.text ?? item.extractedText, due: item.understanding?.dueDate ?? DateResolver.resolve(in: item.text ?? "")?.date)) }
            catch { return .unavailable("リマインダーに入れられませんでした。システム設定で許可を確認してください") }
        case "calendar":
            guard let date = item.understanding?.dueDate ?? DateResolver.resolve(in: item.text ?? "")?.date else { return .unavailable("日時が読めていない") }
            let title = item.understanding?.title ?? item.title
            do { return .done(try await EventKitDestinations.addEvent(title: title, notes: item.text ?? item.extractedText, start: date)) }
            catch { return .unavailable("予定に入れられませんでした。システム設定で許可を確認してください") }
        case "copyText":
            guard let text = item.extractedText else { return .unavailable("文字がない") }
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            return .done("文字をコピーしました（\(text.count) 文字）")
        case "remove":
            return .removed("消しました")
        case "pin":
            var updated = item
            updated.pinned.toggle()
            return .updated(updated, updated.pinned ? "ピン留めしました。過去に沈みません" : "ピンを外しました")
        case "zip":
            guard let path = item.path else { return .unavailable("ファイルではない") }
            return await zip(path: path)
        case "jpeg":
            guard let path = item.path else { return .unavailable("画像ではない") }
            return convertToJPEG(path: path)
        case "resize":
            guard let path = item.path else { return .unavailable("画像ではない") }
            return resize(path: path, longEdge: 1600)
        case "translate":
            return .unavailable("翻訳は 1.1 で")
        default:
            return .unavailable("未対応")
        }
    }

    /// ditto で zip。隣に「名前.zip」を作り、ポケットにも入れる。
    private static func zip(path: String) async -> Outcome {
        let src = URL(fileURLWithPath: path)
        let dest = src.deletingPathExtension().appendingPathExtension("zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", src.path, dest.path]
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return .unavailable("zip に失敗")
        }
        guard process.terminationStatus == 0 else { return .unavailable("zip に失敗") }
        let size = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? nil
        return .produced(Item.file(path: dest.path, byteCount: size), "zip にしました")
    }

    private static func convertToJPEG(path: String) -> Outcome {
        let src = URL(fileURLWithPath: path)
        guard let image = NSImage(contentsOf: src), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .unavailable("読めない画像") }
        let dest = src.deletingPathExtension().appendingPathExtension("jpg")
        guard write(cg, to: dest, type: .jpeg) else { return .unavailable("書き出しに失敗") }
        let size = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? nil
        return .produced(Item.file(path: dest.path, byteCount: size), "JPG にしました")
    }

    private static func resize(path: String, longEdge: CGFloat) -> Outcome {
        let src = URL(fileURLWithPath: path)
        guard let image = NSImage(contentsOf: src), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .unavailable("読めない画像") }
        let w = CGFloat(cg.width), h = CGFloat(cg.height)
        let scale = min(1, longEdge / max(w, h))
        let size = CGSize(width: (w * scale).rounded(), height: (h * scale).rounded())
        guard let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .unavailable("変換に失敗") }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(origin: .zero, size: size))
        guard let out = ctx.makeImage() else { return .unavailable("変換に失敗") }
        let name = src.deletingPathExtension().lastPathComponent + "-\(Int(size.width))"
        let dest = src.deletingLastPathComponent().appendingPathComponent(name).appendingPathExtension("jpg")
        guard write(out, to: dest, type: .jpeg) else { return .unavailable("書き出しに失敗") }
        let bytes = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? nil
        return .produced(Item.file(path: dest.path, byteCount: bytes), "長辺 \(Int(size.width > size.height ? size.width : size.height)) px にしました")
    }

    private static func write(_ image: CGImage, to url: URL, type: UTType) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else { return false }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }
}
