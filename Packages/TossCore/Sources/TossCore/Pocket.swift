import Foundation

/// ポケットの中身。新しい物が先頭。消さない。50 件を超えた古い物は「過去」に沈み、30 日で消える（ピン留めは残る）。
public struct Pocket: Codable, Sendable, Equatable {
    public static let recentLimit = 50
    public static let pastRetention: TimeInterval = 30 * 24 * 60 * 60

    public private(set) var items: [Item]
    /// 押された行き先の回数（学習用。1.0 では数えるだけで、並び替えは週 1 回）。
    public private(set) var pressCounts: [String: Int]

    public init(items: [Item] = [], pressCounts: [String: Int] = [:]) {
        self.items = items
        self.pressCounts = pressCounts
    }

    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }

    /// 棚に見える分。
    public var recent: [Item] { Array(items.prefix(Self.recentLimit)) }
    /// 沈んだ分。
    public var past: [Item] { Array(items.dropFirst(Self.recentLimit)) }

    public mutating func add(_ item: Item) {
        items.insert(item, at: 0)
    }

    public mutating func remove(id: UUID) {
        items.removeAll { $0.id == id }
    }

    public mutating func update(_ item: Item) {
        guard let i = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[i] = item
    }

    public func item(id: UUID) -> Item? {
        items.first { $0.id == id }
    }

    public mutating func pressed(destination id: String) {
        pressCounts[id, default: 0] += 1
    }

    /// 過去に沈んで 30 日たった物を消す。ピン留めは消さない。
    public mutating func purge(now: Date = Date()) {
        let limit = now.addingTimeInterval(-Self.pastRetention)
        let keep = recent
        let pastKept = past.filter { $0.pinned || $0.createdAt > limit }
        items = keep + pastKept
    }
}

/// ポケットを JSON で保存する。1.0 の暗号化は次のコミットで足す（Keychain の鍵 + CryptoKit）。
public actor PocketStore {
    private let url: URL
    public private(set) var pocket: Pocket

    public init(url: URL) {
        self.url = url
        self.pocket = Self.load(from: url)
    }

    public func add(_ item: Item) -> Pocket {
        pocket.add(item)
        save()
        return pocket
    }

    public func remove(id: UUID) -> Pocket {
        pocket.remove(id: id)
        save()
        return pocket
    }

    public func update(_ item: Item) -> Pocket {
        pocket.update(item)
        save()
        return pocket
    }

    public func pressed(destination id: String) -> Pocket {
        pocket.pressed(destination: id)
        save()
        return pocket
    }

    public func purge(now: Date = Date()) -> Pocket {
        pocket.purge(now: now)
        save()
        return pocket
    }

    public func snapshot() -> Pocket { pocket }

    private static func load(from url: URL) -> Pocket {
        guard let data = try? Data(contentsOf: url) else { return Pocket() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(Pocket.self, from: data)) ?? Pocket()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try encoder.encode(pocket).write(to: url, options: .atomic)
        } catch {
            // 保存に失敗しても落とさない。次の変更で再試行する。
        }
    }
}
