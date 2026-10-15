import SwiftUI
import TossCore

/// ポケットの表示用の状態。
@MainActor
@Observable
final class PocketModel {
    var items: [Item] = []
    /// 落ちてくる途中か、見えているか（登場の弾みに使う）
    var visible = false
    var pastCount = 0
    var toast: String?
    var expanded: Set<UUID> = []
    var onAction: ((Item, Destination) -> Void)?

    func apply(_ pocket: Pocket) {
        items = pocket.recent
        pastCount = pocket.past.count
    }

    func press(_ destination: Destination, on item: Item) {
        onAction?(item, destination)
    }
}
