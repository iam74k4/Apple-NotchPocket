import SwiftUI
import TossCore
import UniformTypeIdentifiers

let tossTeal = Color(red: 0.30, green: 0.78, blue: 0.83)
let tossInk = Color(red: 0.02, green: 0.16, blue: 0.17)

/// ポケット。上に「やること」、下に「投げた物」。1 物 2 行 1 ボタン。
/// 青緑に塗るのは、選んでいる行の主ボタン（Enter で起きること）だけ。
struct PocketView: View {
    var model: PocketModel
    @FocusState private var askFocus: Bool
    @Environment(\.openSettings) private var openSettings

    /// 並びの高さの上限。ポケット全体が上限を超えて、聞く欄が切れないように、ほかの段の分を引く
    private var listMaxHeight: CGFloat {
        var h = PocketModel.maxHeight - 24 - 40   // 内側の余白、聞く欄と間隔
        if model.storeNotice != nil || model.licenseNotice != nil || model.intelligence.notice != nil { h -= 52 }
        if model.answer != nil { h -= 180 }
        if model.toast != nil { h -= 40 }
        return max(120, h)
    }

    private var isEmpty: Bool { model.items.isEmpty && model.pastItems.isEmpty && model.answer == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            notice
            if isEmpty {
                VStack(spacing: 4) {
                    Text("まだ空です。机の上の物をノッチへ投げてください。")
                        .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.85))
                    Text("頼まれごとには返事の下書きを、期限にはリマインダーを用意します。")
                        .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
                }
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
            } else if !model.items.isEmpty || !model.pastItems.isEmpty {
                list
            }
            if let answer = model.answer { AnswerCard(answer: answer, model: model) }
            askField
            if let toast = model.toast { messageRow(toast) }
        }
        .padding(12)
        .frame(width: PocketModel.width, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.contentHeight = $0 }
        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.14)))
        .background { TranslationRunner(model: model) }
        .colorScheme(.dark)
        .scaleEffect(model.visible ? 1 : 0.94, anchor: .top)
        .offset(y: model.visible ? 0 : -14)
        .opacity(model.visible ? 1 : 0)
        .animation(model.visible ? .spring(duration: 0.42, bounce: 0.32) : .easeIn(duration: 0.16), value: model.visible)
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .onChange(of: model.askFocused) { _, focused in if askFocus != focused { askFocus = focused } }
        .onChange(of: askFocus) { _, focused in if model.askFocused != focused { model.askFocused = focused } }
        .onChange(of: model.settingsRequest) { _, requested in
            guard requested else { return }
            model.settingsRequest = false
            NSApp.activate()
            openSettings()
        }
    }

    // MARK: 知らせ（鍵か Apple Intelligence。1 本だけ）

    @ViewBuilder private var notice: some View {
        if let text = model.storeNotice {
            NoticeRow(symbol: "exclamationmark.triangle.fill", text: text) { EmptyView() }
        } else if let text = model.licenseNotice {
            NoticeRow(symbol: "key.fill", text: text) {
                SettingsLink { Text(LicenseManager.shared.actionTitle) }.buttonStyle(PillButtonStyle(plain: false))
            }
        } else if let text = model.intelligence.notice {
            NoticeRow(symbol: model.intelligence == .notReady ? "hourglass" : "sparkle", text: text) {
                if model.intelligence.canFix {
                    Button("設定を開く") { Intelligence.openSettings() }.buttonStyle(PillButtonStyle(plain: false))
                }
            }
        }
    }

    // MARK: 並び

    private var list: some View {
        let actions = model.actions
        let rest = model.rest
        return ScrollViewReader { proxy in
            ScrollView {
                // 行が「やること」と「投げた物」の間を移るので、同じ id の行を使い回す LazyVStack は使わない（古い見た目が残る）
                VStack(alignment: .leading, spacing: 4) {
                    Color.clear.frame(height: 0).id("top")
                    if !actions.isEmpty {
                        SectionLabel(title: "やること", count: actions.count)
                        ForEach(actions) { action in PocketRow(item: action.item, action: action, model: model) }
                        if !rest.isEmpty { SectionLabel(title: "投げた物", count: rest.count).padding(.top, 6) }
                    }
                    ForEach(rest) { item in PocketRow(item: item, action: nil, model: model) }
                    if model.pastCount > 0 {
                        Button { withAnimation(.easeOut(duration: 0.2)) { model.showPast.toggle() } } label: {
                            HStack(spacing: 4) {
                                Text(model.showPast ? String(localized: "過去を閉じる") : String(localized: "過去 \(model.pastCount) 件"))
                                Image(systemName: model.showPast ? "chevron.down" : "chevron.right").font(.system(size: 8.5, weight: .semibold))
                            }
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).padding(.leading, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if model.showPast {
                            ForEach(model.pastItems) { item in PocketRow(item: item, action: nil, model: model, isPast: true) }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .frame(maxHeight: listMaxHeight)
            .onChange(of: model.visible) { _, shown in
                guard shown else { return }
                proxy.scrollTo(model.selectedID.map { AnyHashable($0) } ?? AnyHashable("top"), anchor: .center)
                model.scrollTarget = nil
            }
            .onChange(of: model.scrollTarget) { _, id in
                guard let id, model.visible else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) }
                model.scrollTarget = nil
            }
        }
    }

    // MARK: 聞く

    private var askField: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkle").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.62))
                .accessibilityHidden(true)
            TextField("ポケットに聞く（例: 合計はいくら？）", text: Bindable(model).question)
                .textFieldStyle(.plain)
                .accessibilityLabel("ポケットに聞く")
                .font(.system(size: 12.5))
                .focused($askFocus)
                .onSubmit { model.onAsk?(model.question) }
            if askFocus, !model.question.isEmpty {
                Text("⏎").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.1)))
    }

    // MARK: 知らせの行（何かしたときだけ）

    private func messageRow(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.85))
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            if model.toastUndoable {
                Button("取り消す") { model.onUndo?() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(.horizontal, 4)
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }
}

/// 「やること 2」「投げた物 4」の小見出し。
struct SectionLabel: View {
    let title: LocalizedStringKey
    let count: Int

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Text("\(count)").contentTransition(.numericText(value: Double(count)))
        }
        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5))
        .padding(.leading, 4).padding(.bottom, 2)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 鍵や Apple Intelligence の知らせ。地は白 6%、ボタンは灰。
private struct NoticeRow<Action: View>: View {
    let symbol: String
    let text: String
    @ViewBuilder var action: Action

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.62))
                .accessibilityHidden(true)
            Text(text).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.85)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            action
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// 「聞く」の答え。欄のすぐ上に流れ込む。質問は欄に残るので、ここには出さない。
struct AnswerCard: View {
    let answer: PocketModel.Answer
    var model: PocketModel

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            HStack(alignment: .lastTextBaseline, spacing: 5) {
                Text(answer.text.isEmpty ? String(localized: "考えています…") : answer.text)
                    .font(.system(size: 13))
                    .foregroundStyle(answer.text.isEmpty ? .white.opacity(0.5) : .white)
                    .textSelection(.enabled)
                    .lineLimit(8)
                    .fixedSize(horizontal: false, vertical: true)
                if !answer.done { Circle().fill(.white.opacity(0.45)).frame(width: 5, height: 5) }
            }
            Spacer(minLength: 6)
            if answer.done, !answer.text.isEmpty {
                Button("コピー") { copyToPasteboard(answer.text); model.toast = String(localized: "答えをコピーしました") }
                    .buttonStyle(.plain)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.62))
            }
        }
        .padding(.vertical, 9).padding(.horizontal, 12)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// 行。[○] 見出し / いちばん要る 1 行 [主ボタン] […]。
/// 主ボタンは NextActions.primary で決め、行・Enter・メニューで同じ物を使う。選んでいる行だけ青緑。
struct PocketRow: View {
    let item: Item
    let action: NextAction?
    var model: PocketModel
    var isPast = false

    private var thinking: Bool { model.thinkingIDs.contains(item.id) }
    private var headline: String { item.understanding?.title ?? item.title }
    private var selected: Bool { !isPast && model.selectedID == item.id }
    private var primary: Destination { NextActions.primary(for: item) }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if action != nil {
                Button { model.press(Destinations.markDone, on: item) } label: {
                    Image(systemName: "circle").font(.system(size: 15, weight: .regular)).foregroundStyle(.white.opacity(0.35))
                        .frame(width: 20, height: 20).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("済みにする")
                .help("済みにする")
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    if item.doneAt != nil {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
                            .accessibilityLabel("済み")
                    }
                    if item.kind == .file || item.kind == .image {
                        Image(nsImage: Self.icon(for: item)).resizable().frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                    }
                    Text(headline).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(.white)
                        .lineLimit(1).truncationMode(.tail)
                }
                .frame(minHeight: 20)
                glance
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 2) {
                if isPast {
                    Button("戻す") { model.onBringBack?(item.id) }.buttonStyle(PillButtonStyle(plain: false))
                } else {
                    Button(Self.name(of: primary, for: item)) { model.press(primary, on: item) }
                        .buttonStyle(PillButtonStyle(plain: false, accent: selected))
                    Menu { menuContent } label: {
                        Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold))
                    }
                    .menuStyle(.button)
                    .buttonStyle(MoreButtonStyle())
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .accessibilityLabel("ほかの行き先")
                    .help("ほかの行き先")
                }
            }
            .frame(minHeight: 20)
            .fixedSize()
            .layoutPriority(1)
        }
        .padding(.vertical, 8).padding(.horizontal, 10)
        .background(selected ? .white.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 10))
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture { if !isPast { model.select(item.id) } }
        .onDrag { dragProvider() }
        .contextMenu { menuContent }
        // 画面読み上げでは 1 行を 1 つにまとめ、行の操作は「アクション」から選べるようにする
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction { if isPast { model.onBringBack?(item.id) } else { model.press(primary, on: item) } }
        .accessibilityActions {
            if isPast {
                Button("戻す") { model.onBringBack?(item.id) }
                Button("消す") { model.press(Destinations.remove, on: item) }
            } else {
                Button(Self.name(of: primary, for: item)) { model.press(primary, on: item) }
                ForEach(Destinations.menu(for: item, primary: primary, isAction: action != nil).flatMap { $0 }) { d in
                    Button(Self.name(of: d, for: item)) { model.press(d, on: item) }
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: item.understanding?.title)
    }

    /// 読み上げる文。見出し、2 行目、済み・やることの別
    private var accessibilityText: String {
        var parts = [headline]
        if thinking && item.understanding == nil {
            parts.append(String(localized: "読んでいます…"))
        } else {
            parts.append(String(Self.joined(Wording.glance(Glance.line(for: item), item: item, overdue: action?.isOverdue() ?? false)).characters))
        }
        if item.doneAt != nil { parts.append(String(localized: "済み")) }
        if action != nil { parts.append(String(localized: "やること")) }
        return parts.joined(separator: "、")
    }

    /// 2 行目。読んでいる間は「読んでいます…」。期限切れの日付だけオレンジ。
    @ViewBuilder private var glance: some View {
        if thinking && item.understanding == nil {
            Text("読んでいます…").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
        } else {
            let g = Glance.line(for: item)
            let text = Self.joined(Wording.glance(g, item: item, overdue: action?.isOverdue() ?? false))
            switch g {
            case .draft:
                Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            case .translation:
                Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62))
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            default:
                Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
            }
        }
    }

    @ViewBuilder private var menuContent: some View {
        if isPast {
            Button("戻す") { model.onBringBack?(item.id) }
            Button("消す", role: .destructive) { model.press(Destinations.remove, on: item) }
        } else {
            let groups = Destinations.menu(for: item, primary: primary, isAction: action != nil)
            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                if index > 0 { Divider() }
                ForEach(group) { d in
                    Button(Self.name(of: d, for: item), role: d == Destinations.remove ? .destructive : nil) { model.press(d, on: item) }
                        .keyboardShortcut(d == Destinations.remove ? KeyboardShortcut(.delete, modifiers: .command) : nil)
                }
            }
        }
    }

    /// 行き先の表示名。訳があれば「訳をコピー」、ピン留め済みなら「ピンを外す」。
    static func name(of d: Destination, for item: Item) -> String {
        switch d.id {
        case Destinations.translate.id where item.translated != nil: return String(localized: "訳をコピー")
        case Destinations.pin.id where item.pinned: return String(localized: "ピンを外す")
        case Destinations.markDone.id: return String(localized: "済みにする")
        default: return Wording.local(d.name)
        }
    }

    static func joined(_ segments: [Wording.Segment]) -> AttributedString {
        var out = AttributedString()
        for (i, s) in segments.enumerated() {
            if i > 0 { out += AttributedString(" · ") }
            var part = AttributedString(s.text)
            if s.warn { part.foregroundColor = .orange }
            out += part
        }
        return out
    }

    /// 拡張子から引いた Finder のアイコン（ファイルには触らない）
    static func icon(for item: Item) -> NSImage {
        let ext = ((item.path ?? item.title) as NSString).pathExtension
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? (item.kind == .image ? .image : .data))
    }

    private func dragProvider() -> NSItemProvider {
        if item.path != nil {
            guard let path = FileAccess.prepare(item)?.path else { return NSItemProvider() }
            return NSItemProvider(contentsOf: URL(fileURLWithPath: path)) ?? NSItemProvider()
        }
        return NSItemProvider(object: (item.text ?? item.title) as NSString)
    }
}

@MainActor
func copyToPasteboard(_ text: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(text, forType: .string)
}

/// 行の「…」。地は無く、白 45% の点 3 つ。
struct MoreButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(configuration.isPressed ? 0.85 : 0.45))
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
    }
}

struct RoundIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 22, height: 22)
            .background(.white.opacity(configuration.isPressed ? 0.22 : 0.12), in: Circle())
    }
}

struct PillButtonStyle: ButtonStyle {
    var plain: Bool
    var accent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(accent ? tossInk : (plain ? .white.opacity(0.62) : .white))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(accent ? tossTeal : (plain ? .clear : .white.opacity(0.12)), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
