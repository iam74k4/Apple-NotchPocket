import AppKit
import Foundation
import PDFKit
import TossCore
import Vision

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
            if textExtensions.contains(ext) {
                if ext == "rtf", size > maxRTFBytes { return nil }
                return await Task.detached(priority: .userInitiated) { plain(url) }.value
            }
            return nil
        case .text, .url:
            return nil
        }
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

    nonisolated private static func plain(_ url: URL) -> String? {
        if url.pathExtension.lowercased() == "rtf", let data = try? Data(contentsOf: url),
           let attributed = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            return String(attributed.string.prefix(limit))
        }
        // 先頭だけを読む。途中で切れた文字は置き換え文字になるが、読む分には困らない
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: headBytes), !data.isEmpty else { return nil }
        let s = String(decoding: data, as: UTF8.self)
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// 画像の文字。日本語と英語。
    private static func ocr(_ url: URL) async -> String? {
        // 画像の読み込みも画面の外で
        guard let cg = await Task.detached(priority: .userInitiated, operation: { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, nil)
        }).value else { return nil }
        return await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { request, _ in
                let lines = (request.results as? [VNRecognizedTextObservation])?.compactMap { $0.topCandidates(1).first?.string } ?? []
                let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: text.isEmpty ? nil : String(text.prefix(limit)))
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["ja-JP", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cg, options: [:])
            DispatchQueue.global(qos: .userInitiated).async {
                do { try handler.perform([request]) } catch { continuation.resume(returning: nil) }
            }
        }
    }
}
