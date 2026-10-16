import XCTest
import TossCore
@testable import Toss

/// 固定の入力セットで、読みの正答率を測る。Apple Intelligence が使える Mac でだけ動く（CI では飛ばす）。
/// `make eval` で回す。仕様の線: 種類の正答率 8 割。
final class ReadingEvalTests: XCTestCase {
    struct Fixture: Decodable {
        var id: String
        var kind: String
        var text: String?
        var title: String?
        var extracted: String?
        var expectKind: String
        var expectDraft: Bool?
        var expectDue: Bool?
        var expectFact: String?
    }

    func testReadingAccuracy() async throws {
        guard let understander = FoundationModelsUnderstander.makeIfAvailable() else {
            throw XCTSkip("Apple Intelligence が使えない")
        }
        FoundationModelsUnderstander.trace = { print("EVAL trace: \($0)") }
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/reading.json")
        let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: url))
        var kindOK = 0, draftOK = 0, draftTotal = 0, dueOK = 0, dueTotal = 0, factOK = 0, factTotal = 0
        var misses: [String] = []
        for f in fixtures {
            let item: Item
            switch f.kind {
            case "text": item = Item.text(f.text!)!
            case "url": item = Item.url(URL(string: f.text!)!)
            default:
                var i = Item(kind: f.kind == "image" ? .image : .file, title: f.title!, path: "/tmp/" + f.title!)
                i.extractedText = f.extracted
                item = i
            }
            let read: Understanding?
            do { read = try await understander.understand(item) } catch { misses.append("\(f.id): error \(error)"); continue }
            guard let u = read else { misses.append("\(f.id): nil"); continue }
            if u.kind.hasPrefix(f.expectKind) { kindOK += 1 } else { misses.append("\(f.id): kind \(u.kind) ≠ \(f.expectKind)") }
            if let d = f.expectDraft {
                draftTotal += 1
                if (u.draft != nil) == d { draftOK += 1 } else { misses.append("\(f.id): draft \(u.draft ?? "nil")") }
            }
            if let due = f.expectDue {
                dueTotal += 1
                if (u.dueDate != nil) == due { dueOK += 1 } else { misses.append("\(f.id): due \(String(describing: u.dueDate))") }
            }
            if let fact = f.expectFact {
                factTotal += 1
                // 空白の有無は問わない（「3万円」と「3 万円」は同じ）
                let all = (u.facts.map(\.value) + [u.title]).joined(separator: " ")
                let squash: (String) -> String = { $0.filter { !$0.isWhitespace } }
                if squash(all).contains(squash(fact)) { factOK += 1 } else { misses.append("\(f.id): fact \(fact) not in \(all)") }
            }
            print("EVAL \(f.id) | \(u.kind) | \(u.title) | facts=\(u.facts.map { "\($0.label)=\($0.value)" }) | due=\(u.dueDate.map { "\($0)" } ?? "-") | draft=\(u.draft ?? "-")")
        }
        let n = fixtures.count
        print("EVAL kind \(kindOK)/\(n)  draft \(draftOK)/\(draftTotal)  due \(dueOK)/\(dueTotal)  fact \(factOK)/\(factTotal)")
        for m in misses { print("EVAL miss: \(m)") }
        XCTAssertGreaterThanOrEqual(Double(kindOK) / Double(n), 0.8, "種類の正答率が 8 割を切った")
    }

    /// 英語の利用者向け（表示が英語）。見出しと事実が英語で、種類と期限と金額が合っているか。
    func testEnglishReading() async throws {
        guard FoundationModelsUnderstander.makeIfAvailable() != nil else { throw XCTSkip("Apple Intelligence が使えない") }
        let understander = FoundationModelsUnderstander(language: .english)
        func file(_ title: String, _ text: String, _ kind: ItemKind = .file) -> Item {
            var i = Item(kind: kind, title: title, path: "/tmp/" + title)
            i.extractedText = text
            return i
        }
        let cases: [(id: String, item: Item, kind: String, due: Bool?, fact: String?)] = [
            ("e1", Item.text("Hi, this is Mark. Could you send me the signed contract by Friday? Thanks.")!, "依頼", true, nil),
            ("e2", Item.text("The server maintenance is scheduled for October 20 at 10 PM. Expect about 15 minutes of downtime.")!, "情報", true, nil),
            ("e3", file("Invoice-1042.pdf", "INVOICE #1042\nBill to: Acme Inc.\nInvoice date: October 12, 2026\nDue date: November 11, 2026\nSubtotal $1,200.00\nTax $96.00\nTotal $1,296.00"), "書類", true, "1,296.00"),
            ("e4", file("IMG_3001.HEIC", "BLUE BOTTLE COFFEE\nLatte 6.50\nCroissant 4.75\nSubtotal 11.25\nTax 1.00\nTotal 12.25\nCash 20.00\nChange 7.75", .image), "画像", nil, "12.25"),
            ("e5", Item.text("Groceries: milk, eggs, bread, coffee beans")!, "メモ", nil, nil),
            ("e6", Item.url(URL(string: "https://developer.apple.com/documentation/appkit/nspanel")!), "リンク", nil, nil),
        ]
        var ok = 0, checks = 0
        let japanese: (String) -> Bool = { $0.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) } }
        for c in cases {
            let u: Understanding
            do { guard let r = try await understander.understand(c.item) else { print("EVAL en \(c.id) nil"); continue }; u = r }
            catch { print("EVAL en \(c.id) error \(error)"); continue }
            var problems: [String] = []
            checks += 1; if u.kind.hasPrefix(c.kind) { ok += 1 } else { problems.append("kind \(u.kind)") }
            checks += 1; if !japanese(u.title) { ok += 1 } else { problems.append("title in Japanese") }
            if let due = c.due { checks += 1; if (u.dueDate != nil) == due { ok += 1 } else { problems.append("due \(String(describing: u.dueDate))") } }
            if let fact = c.fact { checks += 1; if (u.facts.map(\.value) + [u.title]).joined(separator: " ").contains(fact) { ok += 1 } else { problems.append("fact \(fact)") } }
            print("EVAL en \(c.id) \(problems.isEmpty ? "ok" : "MISS " + problems.joined(separator: ", ")) | \(u.title) | facts=\(u.facts.map { "\($0.label)=\($0.value)" }) | draft=\(u.draft ?? "-")")
        }
        print("EVAL en \(ok)/\(checks)")
    }

}
