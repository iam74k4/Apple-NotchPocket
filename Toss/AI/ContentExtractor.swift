import AppKit
import Foundation
import PDFKit
import TossCore
@preconcurrency import Vision

/// 投げられたファイルから文字を取り出す。PDF は PDFKit、文書は読むだけ、画像は Vision の OCR。すべて端末内。
enum ContentExtractor {
    static let textExtensions: Set<String> = ["txt", "md", "markdown", "csv", "tsv", "json", "yml", "yaml", "swift", "py", "js", "ts", "html", "htm", "rtf", "log", "xml", "toml", "ini"]
    static let limit = 6000

    /// 読むのは先頭だけ（何 GB のログでも、メモリに丸ごと載せない）
    static let headBytes = 256 * 1024
    /// これより大きい画像と RTF は読まない（読むのに時間とメモリを食いすぎる）
    static let maxImageBytes: Int64 = 60 * 1024 * 1024
    static let maxRTFBytes: Int64 = 8 * 1024 * 1024

    /// 画面を止めないよう、読むのは画面の外で。
    static func extract(_ item: Item) async -> String? {
        guard let path = item.path else { return nil }
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
        switch item.kind {
        case .image:
            guard size <= maxImageBytes else { return nil }
            return await ocr(url)
        case .file:
            if ext == "pdf" { return await Task.detached(priority: .userInitiated) { pdf(url) }.value }
            if let type = officeTypes[ext], size <= maxRTFBytes { return await Task.detached(priority: .userInitiated) { office(url, type: type) }.value }
            if textExtensions.contains(ext) {
                if ext == "rtf", size > maxRTFBytes { return nil }
                return await Task.detached(priority: .userInitiated) { plain(url) }.value
            }
            return nil
        case .text, .url:
            return nil
        }
    }

    /// Word と OpenDocument の文書。AppKit の読み込みで文字だけ取る（.pages は読めない）
    nonisolated static let officeTypes: [String: NSAttributedString.DocumentType] = ["docx": .officeOpenXML, "doc": .docFormat, "odt": .openDocument]

    nonisolated private static func office(_ url: URL, type: NSAttributedString.DocumentType) -> String? {
        guard let attributed = try? NSAttributedString(url: url, options: [.documentType: type], documentAttributes: nil) else { return nil }
        let trimmed = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    nonisolated private static func pdf(_ url: URL) -> String? {
        guard let doc = PDFDocument(url: url) else { return nil }
        var out = ""
        for i in 0..<min(doc.pageCount, 8) {
            if let s = doc.page(at: i)?.string { out += s + "\n" }
            if out.count > limit { break }
        }
        let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// 先頭だけを文字にする。UTF-8（途中で切れた最後の文字は捨てる）、だめなら Shift_JIS、EUC-JP、UTF-16。どれでもなければ nil
    nonisolated static func decode(_ data: Data) -> String? {
        for cut in 0...3 where data.count > cut {
            if let s = String(data: data.dropLast(cut), encoding: .utf8) { return s }
        }
        for encoding: String.Encoding in [.shiftJIS, .japaneseEUC, .utf16] {
            if let s = String(data: data, encoding: encoding), !s.contains("\u{FFFD}") { return s }
        }
        return nil
    }

    nonisolated private static func plain(_ url: URL) -> String? {
        if url.pathExtension.lowercased() == "rtf", let data = try? Data(contentsOf: url),
           let attributed = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            return String(attributed.string.prefix(limit))
        }
        // 先頭だけを読む。途中で切れた文字は置き換え文字になるが、読む分には困らない
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: headBytes), !data.isEmpty else { return nil }
        guard let s = decode(data) else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// 画像の文字。日本語と英語。
    private static func ocr(_ url: URL) async -> String? {
        // 画像の読み込みも画面の外で。大きな画像は長辺 4096 px に縮めて読む（何億画素でもメモリを食わない。文字は十分読める）
        guard let cg = await Task.detached(priority: .userInitiated, operation: { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceThumbnailMaxPixelSize: 4096,
                                            kCGImageSourceCreateThumbnailWithTransform: true]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }).value else { return nil }
        return await withCheckedContinuation { continuation in
            // 完了の知らせと失敗が両方来ても、返すのは 1 回だけ（2 回返すと落ちる）
            let once = ResumeOnce(continuation)
            let request = VNRecognizeTextRequest { request, _ in
                let lines = (request.results as? [VNRecognizedTextObservation])?.compactMap { $0.topCandidates(1).first?.string } ?? []
                let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                once.resume(text.isEmpty ? nil : String(text.prefix(limit)))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ja-JP", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do { try handler.perform([request]) } catch { once.resume(nil) }
            }
        }
    }
}

/// 続きを 1 回だけ返す。
final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String?, Never>?

    init(_ continuation: CheckedContinuation<String?, Never>) { self.continuation = continuation }

    func resume(_ value: String?) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}
