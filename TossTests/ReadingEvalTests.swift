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
}
