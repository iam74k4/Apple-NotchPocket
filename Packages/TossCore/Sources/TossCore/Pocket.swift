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

    /// 同じ物がもう入っているか（同じファイル、同じ文、同じ URL）。過去に沈んだ物も含む。
    public func duplicate(of item: Item) -> Item? {
        items.first { existing in
            guard existing.kind == item.kind else { return false }
            switch item.kind {
            case .file, .image: return existing.path != nil && existing.path == item.path
            case .text, .url: return existing.text != nil && existing.text == item.text
            }
        }
    }

    /// 消した物を元の場所に戻す（取り消し）。投げた時刻の順に差し込む。もうあれば何もしない。
    public mutating func restore(_ item: Item) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        let i = items.firstIndex { $0.createdAt < item.createdAt } ?? items.count
        items.insert(item, at: i)
    }

    /// 今入っている物に、変えたい所だけを当てる（読み終わりとピン留めが同時でも、片方を消さない）。
    public mutating func modify(id: UUID, _ change: (inout Item) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        change(&items[i])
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
    /// 開けない保存を退避できなかったときは、上書きしないよう保存を止める
    private var canSave = true
    public private(set) var pocket: Pocket
    /// 開けなかった保存を退避した先。鍵が違う、壊れている。上書きせずに残す（次に開ける鍵で起動したら取り込む）。
    public private(set) var setAside: URL?
    /// 退避してあった保存から取り込んだ項目の数。
    public private(set) var restoredCount = 0

    public init(url: URL, cipher: any PocketCipher = PlainCipher(), legacyURL: URL? = nil, now: Date = Date()) {
        self.url = url
        self.cipher = cipher
        var setAside: URL?
        var canSave = true
        var pocket = Pocket()
        let exists = FileManager.default.fileExists(atPath: url.path)
        if exists, (try? Data(contentsOf: url)) == nil {
            // 保存はあるのに読めない（権限、壊れたディスク）。上書きしないよう、この起動では保存しない
            canSave = false
        } else if let data = try? Data(contentsOf: url) {
            if let opened = Self.open(data, cipher: cipher) {
                pocket = opened
            } else {
                // 開けない保存は消さない。中身をそのまま別の名前で書き出し、空から始める。書き出せなければ保存しない
                setAside = Self.setAside(data, near: url, now: now)
                canSave = setAside != nil
            }
        } else if let legacyURL, let data = try? Data(contentsOf: legacyURL), let legacy = Self.decode(data) {
            pocket = legacy
            Self.write(legacy, to: url, cipher: cipher)
            try? FileManager.default.removeItem(at: legacyURL)
        }
        // 以前に退避した保存で、今の鍵で開ける物があれば取り込む（鍵束が一時的に使えなかった、など）
        // 取り込みは投げた時刻の順に差し込む（古い保存の物が、新しい物の上に来ない）。保存できたあとで印を付け替える
        var restored = 0
        var merged: [URL] = []
        if canSave {
            for backup in Self.backups(near: url) where backup != setAside && !FileManager.default.fileExists(atPath: backup.path + ".merged") {
                guard let data = try? Data(contentsOf: backup), let old = Self.open(data, cipher: cipher) else { continue }
                let known = Set(pocket.items.map(\.id))
                for item in old.items where !known.contains(item.id) {
                    pocket.restore(item)
                    restored += 1
                }
                merged.append(backup)
            }
        }
        self.pocket = pocket
        self.setAside = setAside
        self.restoredCount = restored
        self.canSave = canSave
        if canSave, restored > 0 || setAside != nil || !merged.isEmpty {
            if Self.write(pocket, to: url, cipher: cipher) {
                for backup in merged {
                    let done = backup.deletingLastPathComponent().appendingPathComponent(backup.lastPathComponent.replacingOccurrences(of: "unreadable", with: "restored"))
                    if (try? FileManager.default.moveItem(at: backup, to: done)) == nil {
                        // 名前を変えられなければ、取り込み済みの印を横に置く（消さない。次の起動で二度取り込まない）
                        FileManager.default.createFile(atPath: backup.path + ".merged", contents: Data())
                    }
                }
            } else {
                self.restoredCount = 0   // 保存できなかったので、次の起動でもう一度取り込む
            }
        }
    }

    /// この起動では保存しない（読めない保存を上書きしないため）
    public var isReadOnly: Bool { !canSave }

    /// 封を開けて読む。封を開けられなければ、封をしていない古い保存として読んでみる。
    private static func open(_ data: Data, cipher: any PocketCipher) -> Pocket? {
        if let opened = try? cipher.open(data), let pocket = decode(opened) { return pocket }
        return decode(data)
    }

    private static func setAside(_ data: Data, near url: URL, now: Date) -> URL? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withFullDate, .withTime]
        let stamp = f.string(from: now).replacingOccurrences(of: ":", with: "")
        let dir = url.deletingLastPathComponent()
        for n in 1...99 {
            let dest = dir.appendingPathComponent("pocket.unreadable-\(stamp)\(n == 1 ? "" : "-\(n)").bin")
            guard !FileManager.default.fileExists(atPath: dest.path) else { continue }
            return (try? data.write(to: dest, options: .withoutOverwriting)) != nil ? dest : nil
        }
        return nil
    }

    private static func backups(near url: URL) -> [URL] {
        let dir = url.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        return names.filter { $0.hasPrefix("pocket.unreadable-") && $0.hasSuffix(".bin") }.sorted().map { dir.appendingPathComponent($0) }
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

    /// 変えたい所だけを、今入っている物に当てる。待っている間に別の変更が入っても消さない。
    public func modify(id: UUID, _ change: @Sendable (inout Item) -> Void) -> Pocket {
        pocket.modify(id: id, change)
        save()
        return pocket
    }

    public func pressed(destination id: String) -> Pocket {
        pocket.pressed(destination: id)
        save()
        return pocket
    }

    /// 投げた物を入れる。同じ物がもう入っていれば、新しく足さずに先頭へ戻す。足したら true、戻したら false
    /// needsReading: 新しく入った、または同じ場所のファイルの中身が変わっていて、読み直しが要る
    public func receive(_ item: Item, now: Date = Date()) -> (pocket: Pocket, added: Bool, item: Item, needsReading: Bool) {
        if let existing = pocket.duplicate(of: item) {
            pocket.bringBack(id: existing.id, now: now)
            var changed = false
            if item.kind == .file || item.kind == .image {
                // 同じ場所でも、今投げた物の覚え方（ブックマーク）が正しい。大きさが違えば別の中身なので読み直す
                changed = item.byteCount != existing.byteCount
                pocket.modify(id: existing.id) { current in
                    current.bookmark = item.bookmark ?? current.bookmark
                    current.title = item.title
                    if changed {
                        current.byteCount = item.byteCount
                        current.understanding = nil
                        current.extractedText = nil
                        current.translated = nil
                    }
                }
            }
            save()
            return (pocket, false, pocket.item(id: existing.id) ?? existing, changed)
        }
        pocket.add(item)
        save()
        return (pocket, true, item, true)
    }

    public func restore(_ item: Item) -> Pocket {
        pocket.restore(item)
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
        guard canSave else { return }
        Self.write(pocket, to: url, cipher: cipher)
    }

    /// 保存に失敗しても落とさない。次の変更で再試行する。
    @discardableResult
    private static func write(_ pocket: Pocket, to url: URL, cipher: any PocketCipher) -> Bool {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let sealed = try cipher.seal(try encoder.encode(pocket))
            try sealed.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
