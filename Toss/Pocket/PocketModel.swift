import SwiftUI
import TossCore

/// ポケットの表示用の状態。
@MainActor
@Observable
final class PocketModel {
    var items: [Item] = []
    /// 落ちてくる途中か、見えているか（登場の弾みに使う）
    var visible = false
    /// 描画した中身の高さ。SwiftUI が測って入れる。パネルはこれに合わせる。
    var contentHeight: CGFloat = 160 {
        didSet { if contentHeight != oldValue { onHeightChange?(contentHeight) } }
    }
    var onHeightChange: ((CGFloat) -> Void)?
    var onClose: (() -> Void)?
    /// 翻訳したい項目。TranslationRunner が拾って翻訳し、onTranslated で返す。
    var translationRequest: Item?
    var onTranslated: ((UUID, String) -> Void)?

    static let width: CGFloat = 470
    static let maxHeight: CGFloat = 480
    var pastItems: [Item] = []
    /// 仕舞ったウインドウ
    var windows: [WindowStash.Entry] = []
    var onRestoreWindow: ((CGWindowID) -> Void)?
    var onCloseWindow: ((CGWindowID) -> Void)?
    var onRestoreAll: (() -> Void)?
    var pastCount: Int { pastItems.count }
    /// 過去を開いているか
    var showPast = false
    var onBringBack: ((UUID) -> Void)?
    var toast: String?
    /// 直前に消した物の見出し。あれば下に「元に戻す」を出す（10 秒）
    var undoTitle: String?
    var onUndo: (() -> Void)?
    /// 試用の知らせ（残り 3 日以下、または終わった）。nil なら出さない
    var licenseNotice: String?
    /// 読めないときの知らせ（Apple Intelligence がオフ、準備中、非対応）。読めるなら nil
    var intelligence: Intelligence.Status = .available
    /// いま読んでいる項目（行に「読んでいます」を出す）
    var thinkingIDs: Set<UUID> = []
    /// 「ポケットに聞く」の答え
    struct Answer: Equatable { var question: String; var text: String; var done: Bool }
    var answer: Answer?
    var onAsk: ((String) -> Void)?
    /// ↑↓ で選んでいる行
    var selectedID: UUID?
    /// その行までスクロールする（期限の帯から）
    var scrollTarget: UUID?

    /// キー操作。↑↓ で選ぶ、Enter で既定の行き先、⌫ で消す。
    func moveSelection(_ delta: Int) {
        guard !items.isEmpty else { return }
        let index = items.firstIndex { $0.id == selectedID } ?? -1
        let next = min(max(index + delta, 0), items.count - 1)
        selectedID = items[next].id
    }

    func activateSelection() {
        guard let item = items.first(where: { $0.id == selectedID }) else { return }
        let split = Destinations.split(for: item.kind, suggested: item.understanding?.suggestedDestination, hasText: item.extractedText != nil, hasDue: item.understanding?.dueDate != nil)
        if let first = split.visible.first { press(first, on: item) }
    }

    func removeSelection() {
        guard let item = items.first(where: { $0.id == selectedID }) else { return }
        let index = items.firstIndex { $0.id == item.id } ?? 0
        selectedID = items.count > 1 ? items[min(index + 1, items.count - 1) == index ? max(index - 1, 0) : index + 1].id : nil
        press(Destinations.remove, on: item)
    }
    var expanded: Set<UUID> = []
    var onAction: ((Item, Destination) -> Void)?

    func apply(_ pocket: Pocket) {
        items = pocket.recent
        pastItems = pocket.past
        if pastItems.isEmpty { showPast = false }
    }

    func press(_ destination: Destination, on item: Item) {
        onAction?(item, destination)
    }
}
