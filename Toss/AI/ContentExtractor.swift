import AppKit
import Foundation
import PDFKit
import TossCore
import Vision

/// 投げられたファイルから文字を取り出す。PDF は PDFKit、文書は読むだけ、画像は Vision の OCR。すべて端末内。
enum ContentExtractor {
    static let textExtensions: Set<String> = ["txt", "md", "markdown", "csv", "tsv", "json", "yml", "yaml", "swift", "py", "js", "ts", "html", "htm", "rtf", "log", "xml", "toml", "ini"]
    static let limit = 6000

    static func extract(_ item: Item) async -> String? {
        guard let path = item.path else { return nil }
        let url = URL(fileURLWithPath: path)
        let ext = url.pathExtension.lowercased()
        switch item.kind {
        case .image:
            return await ocr(url)
        case .file:
            if ext == "pdf" { return pdf(url) }
            if textExtensions.contains(ext) { return plain(url) }
            return nil
        case .text, .url:
            return nil
        }
    }

    private static func pdf(_ url: URL) -> String? {
        guard let doc = PDFDocument(url: url) else { return nil }
        var out = ""
        for i in 0..<min(doc.pageCount, 8) {
            if let s = doc.page(at: i)?.string { out += s + "\n" }
            if out.count > limit { break }
        }
        let trimmed = out.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    private static func plain(_ url: URL) -> String? {
        if url.pathExtension.lowercased() == "rtf", let data = try? Data(contentsOf: url),
           let attributed = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
            return String(attributed.string.prefix(limit))
        }
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(limit))
    }

    /// 画像の文字。日本語と英語。
    private static func ocr(_ url: URL) async -> String? {
        guard let image = NSImage(contentsOf: url), let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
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
