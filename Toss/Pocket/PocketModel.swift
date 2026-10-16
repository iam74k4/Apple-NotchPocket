import SwiftUI
import TossCore

/// ポケットの表示用の状態。並びは「やること」（急ぐ順）→「投げた物」（新しい順）→ 過去。
@MainActor
@Observable
final class PocketModel {
    /// アプリの中で 1 つ。メニューバーのメニューも同じ物を見る（起動の順に関わらず、開いたときの中身が今のまま）
    static let shared = PocketModel()

    var items: [Item] = []
    /// 落ちてくる途中か、見えているか（登場の弾みに使う）
    /// 閉じている間に出た知らせは、開いたときから数えて消す（見ないまま消えないように）
    var visible = false {
        didSet { if visible, !oldValue { expireToast(after: toastUndoable ? .seconds(10) : toastLifetime) } }
    }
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
    static let maxHeight: CGFloat = 560
    var pastItems: [Item] = []
    var pastCount: Int { pastItems.count }
    /// 過去を開いているか
    var showPast = false
    var onBringBack: ((UUID) -> Void)?

    /// 下の知らせの行。取り消しが無ければ 4 秒（長い文は 8 秒）、あれば 10 秒で消える。数えるのはポケットが見えている間だけ。
    var toast: String? {
        didSet {
            toastUndoable = false
            expireToast(after: toastLifetime)
        }
    }
    private var toastLifetime: Duration { (toast?.count ?? 0) > 30 ? .seconds(8) : .seconds(4) }
    /// 知らせの行に「取り消す」を出しているか（直前の「消す」か「済み」）
    private(set) var toastUndoable = false
    var onUndo: (() -> Void)?
    private var toastExpiry: Task<Void, Never>?

    /// 今の知らせに「取り消す」を付けて、10 秒出す。
    func offerUndo() {
        toastUndoable = true
        expireToast(after: .seconds(10))
    }

    private func expireToast(after delay: Duration) {
        toastExpiry?.cancel()
        guard toast != nil, visible else { return }
        toastExpiry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    /// 保存の知らせ（ポケットを保存できない起動など）。消えない。鍵や Intelligence の知らせより先に出す
    var storeNotice: String?
    /// 試用の知らせ（残り 3 日以下、または終わった）。nil なら出さない
    var licenseNotice: String?
    /// 読めないときの知らせ（Apple Intelligence がオフ、準備中、非対応）。読めるなら nil
    var intelligence: Intelligence.Status = .available
    /// いま読んでいる項目（行に「読んでいます…」を出す）
    var thinkingIDs: Set<UUID> = []
    /// 「ポケットに聞く」の答え
    struct Answer: Equatable { var question: String; var text: String; var done: Bool }
    var answer: Answer?
    var onAsk: ((String) -> Void)?
    /// 書いている途中の答えを止める（Esc で答えを消したとき、続きが戻ってこないように）
    var onCancelAsk: (() -> Void)?
    /// 聞く欄からフォーカスを外す（パネルの最初の応答者を外す）
    var onBlurField: (() -> Void)?
    /// 聞く欄の文。聞いたあとも残す
    var question = ""
    /// 聞く欄にフォーカスがあるか（ビューの FocusState と同期する）
    var askFocused = false
    /// ⌘, で設定を開く合図（ビューが openSettings を呼ぶ）
    var settingsRequest = false
    /// ↑↓ で選んでいる行
    var selectedID: UUID?
    /// その行までスクロールする
    var scrollTarget: UUID?
    /// 前にポケットを開いた時刻。これより後に投げた物があれば、開いたときにそれを選ぶ
    var lastOpenedAt: Date?
    var onAction: ((Item, Destination) -> Void)?

    /// 「やること」を数える時刻。1 分ごとと日付が変わったときに進める（期限を過ぎた支払いが外れる、などを画面に反映する）
    var clock = Date()
    /// やること（急ぐ順）
    var actions: [NextAction] { NextActions.list(items, now: clock) }
    /// やること以外（片付けた物も入る）。ポケットの順のまま
    var rest: [Item] {
        let ids = Set(actions.map(\.id))
        return items.filter { !ids.contains($0.id) }
    }
    /// ↑↓ で動く順。やること → 投げた物。過去は選ばない
    var order: [Item] { actions.map(\.item) + rest }

    /// 開く直前に呼ぶ。前に開いたあとに投げた物があれば一番新しい物、無ければやることの先頭、それも無ければ並びの先頭を選ぶ。
    func prepareForOpen(now: Date = Date()) {
        let order = order
        let fresh = lastOpenedAt.flatMap { last in items.filter { $0.createdAt > last }.max { $0.createdAt < $1.createdAt } }
        let target = fresh?.id ?? order.first?.id
        selectedID = target
        scrollTarget = target
        lastOpenedAt = now
    }

    /// キー操作。↑↓ で選ぶ、Enter で主ボタン、⌫ で消す。
    func moveSelection(_ delta: Int) {
        let order = order
        guard !order.isEmpty else { return }
        let index = order.firstIndex { $0.id == selectedID } ?? (delta > 0 ? -1 : order.count)
        let next = min(max(index + delta, 0), order.count - 1)
        selectedID = order[next].id
        scrollTarget = order[next].id
    }

    func activateSelection() {
        guard let item = order.first(where: { $0.id == selectedID }) else { return }
        press(NextActions.primary(for: item), on: item)
    }

    func removeSelection() {
        let order = order
        guard let index = order.firstIndex(where: { $0.id == selectedID }) else { return }
        let item = order[index]
        let neighbor = index + 1 < order.count ? order[index + 1] : (index > 0 ? order[index - 1] : nil)
        selectedID = neighbor?.id
        press(Destinations.remove, on: item)
    }

    /// Esc。答えがあれば消して true（閉じない）。無ければ false（閉じる）。
    func escape() -> Bool {
        guard answer != nil else { return false }
        onCancelAsk?()
        answer = nil
        return true
    }

    /// 行を押したとき。選んで、聞く欄から出る（Enter と ⌫ が行に効くように）
    func select(_ id: UUID) {
        selectedID = id
        if askFocused { blurField() }
    }

    func blurField() {
        askFocused = false
        onBlurField?()
    }

    /// 聞く欄での Esc。文か答えがあれば両方消す。どちらも無ければフォーカスを外す。
    func escapeField() {
        if !question.isEmpty || answer != nil {
            onCancelAsk?()
            question = ""
            answer = nil
        } else {
            blurField()
        }
    }

    func apply(_ pocket: Pocket) {
        items = pocket.recent
        pastItems = pocket.past
        if pastItems.isEmpty { showPast = false }
        if let id = selectedID, !items.contains(where: { $0.id == id }) { selectedID = nil }
    }

    func press(_ destination: Destination, on item: Item) {
        onAction?(item, destination)
    }
}
