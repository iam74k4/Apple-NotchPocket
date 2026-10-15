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

    /// 棚に見える分。ピン留めは古くても見える。
    public var recent: [Item] {
        var n = 0
        return items.filter { item in
            if item.pinned { return true }
            n += 1
            return n <= Self.recentLimit
        }
    }
    /// 沈んだ分（ピン留めでない、51 件目から）。
    public var past: [Item] {
        var n = 0
        return items.filter { item in
            if item.pinned { return false }
            n += 1
            return n > Self.recentLimit
        }
    }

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

    /// 過去から棚に戻す。いまの時刻にして先頭へ。
    public mutating func bringBack(id: UUID, now: Date = Date()) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items.remove(at: i)
        item.createdAt = now
        items.insert(item, at: 0)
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

/// ポケットを JSON にして、cipher で封をしてから保存する。
/// 旧版の平文 JSON（legacyURL）があれば読み込んで、封をして保存し直し、平文は消す。
public actor PocketStore {
    private let url: URL
    private let cipher: any PocketCipher
    public private(set) var pocket: Pocket

    public init(url: URL, cipher: any PocketCipher = PlainCipher(), legacyURL: URL? = nil) {
        self.url = url
        self.cipher = cipher
        if let data = try? Data(contentsOf: url), let opened = try? cipher.open(data), let pocket = Self.decode(opened) {
            self.pocket = pocket
        } else if let legacyURL, let data = try? Data(contentsOf: legacyURL), let pocket = Self.decode(data) {
            self.pocket = pocket
            Self.write(pocket, to: url, cipher: cipher)
            try? FileManager.default.removeItem(at: legacyURL)
        } else {
            self.pocket = Pocket()
        }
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

    public func bringBack(id: UUID) -> Pocket {
        pocket.bringBack(id: id)
        save()
        return pocket
    }

    public func purge(now: Date = Date()) -> Pocket {
        pocket.purge(now: now)
        save()
        return pocket
    }

    public func snapshot() -> Pocket { pocket }

    private static func decode(_ data: Data) -> Pocket? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(Pocket.self, from: data)
    }

    private func save() {
        Self.write(pocket, to: url, cipher: cipher)
    }

    /// 保存に失敗しても落とさない。次の変更で再試行する。
    private static func write(_ pocket: Pocket, to url: URL, cipher: any PocketCipher) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let sealed = try cipher.seal(try encoder.encode(pocket))
            try sealed.write(to: url, options: .atomic)
        } catch {
        }
    }
}
