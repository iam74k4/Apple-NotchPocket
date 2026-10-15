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
