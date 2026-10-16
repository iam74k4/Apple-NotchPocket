import SwiftUI
import TossCore
import UniformTypeIdentifiers

let tossTeal = Color(red: 0.30, green: 0.78, blue: 0.83)
let tossInk = Color(red: 0.02, green: 0.16, blue: 0.17)

/// ポケット。1 項目 1 行。行は「AI の見出し」「事実のチップ」「主ボタン 1 つ」だけ。下に「ポケットに聞く」。
struct PocketView: View {
    var model: PocketModel
    @State private var question = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let notice = model.intelligence.notice {
                HStack(spacing: 8) {
                    Image(systemName: model.intelligence == .notReady ? "hourglass" : "sparkle").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tossTeal)
                    Text(notice).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.85)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 6)
                    if model.intelligence.canFix {
                        Button("設定を開く") { Intelligence.openSettings() }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(tossTeal.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            if let notice = model.licenseNotice {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(tossTeal)
                    Text(notice).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
                    Spacer(minLength: 6)
                    SettingsLink { Text(LicenseManager.shared.actionTitle) }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                }
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(tossTeal.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            UpcomingStrip(model: model)
            if let answer = model.answer { AnswerCard(answer: answer, model: model) }
            windowsSection
            if model.items.isEmpty && model.windows.isEmpty && model.answer == nil {
                Text("まだ空です。\n机の上の物を投げてください。壁には投げないでください。")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.62))
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 14)
            } else if !model.items.isEmpty || model.showPast {
                ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 5) {
                        Color.clear.frame(height: 0).id("top")
                        ForEach(model.items) { item in PocketRow(item: item, model: model) }
                        if model.showPast {
                            Text("過去 · 30 日で消える").font(.system(size: 10.5, design: .monospaced)).tracking(1).foregroundStyle(.white.opacity(0.5))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).padding(.leading, 4)
                            ForEach(model.pastItems) { item in PocketRow(item: item, model: model, isPast: true) }
                        }
                    }
                }
                .frame(maxHeight: PocketModel.maxHeight - 150)
                .onChange(of: model.visible) { _, shown in if shown { proxy.scrollTo("top", anchor: .top) } }
                .onChange(of: model.scrollTarget) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
                    model.scrollTarget = nil
                }
                }
            }
            askField
            footer
        }
        .padding(12)
        .frame(width: PocketModel.width, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { model.contentHeight = $0 }
        .background(.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16))
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.14)))
        .colorScheme(.dark)
        .scaleEffect(model.visible ? 1 : 0.94, anchor: .top)
        .offset(y: model.visible ? 0 : -14)
        .opacity(model.visible ? 1 : 0)
        .animation(model.visible ? .spring(duration: 0.42, bounce: 0.32) : .easeIn(duration: 0.16), value: model.visible)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("POCKET").font(.system(size: 10.5, weight: .medium, design: .monospaced)).tracking(1.5).foregroundStyle(.white.opacity(0.62))
            Text("\(model.items.count)").font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
            if model.pastCount > 0 {
                Button(model.showPast ? String(localized: "過去を閉じる") : String(localized: "過去 \(model.pastCount)")) { model.showPast.toggle() }.buttonStyle(PillButtonStyle(plain: true))
            }
            Spacer()
            SettingsLink { Image(systemName: "gearshape").font(.system(size: 11, weight: .semibold)) }.buttonStyle(RoundIconButtonStyle())
                .accessibilityLabel("設定")
            Button { model.onClose?() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }.buttonStyle(RoundIconButtonStyle())
                .accessibilityLabel("ポケットを閉じる")
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder private var windowsSection: some View {
        if !model.windows.isEmpty {
            VStack(spacing: 5) {
                ForEach(model.windows) { w in
                    HStack(spacing: 10) {
                        Group {
                            if let icon = w.icon { Image(nsImage: icon).resizable().interpolation(.high) }
                            else { RoundedRectangle(cornerRadius: 7).fill(Color(red: 0.11, green: 0.44, blue: 0.94)) }
                        }
                        .frame(width: 28, height: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(w.title.isEmpty ? w.appName : w.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                            Text("\(w.appName) · 仕舞ったウインドウ").font(.system(size: 11)).foregroundStyle(.white.opacity(0.62))
                        }
                        Spacer(minLength: 8)
                        Button("戻す") { model.onRestoreWindow?(w.id) }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                        Button { model.onCloseWindow?(w.id) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }.buttonStyle(RoundIconButtonStyle())
                            .accessibilityLabel("\(w.appName) のウインドウを閉じる")
                    }
                    .padding(.vertical, 7).padding(.horizontal, 8)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private var askField: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkle").font(.system(size: 11, weight: .semibold)).foregroundStyle(tossTeal)
            TextField("ポケットに聞く。例: 合計はいくら？", text: $question)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .onSubmit {
                    model.onAsk?(question)
                    question = ""
                }
            if !question.isEmpty {
                Text("⏎").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(.white.opacity(0.1)))
    }

    private var footer: some View {
        HStack {
            TranslationRunner(model: model)
            Text(model.toast ?? "").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(tossTeal).lineLimit(1)
            if model.undoTitle != nil {
                Button("元に戻す ⌘Z") { model.onUndo?() }.buttonStyle(PillButtonStyle(plain: true))
                    .accessibilityLabel("消した物を元に戻す")
            }
            Spacer()
            if model.windows.count > 1 {
                Button("全部戻す") { model.onRestoreAll?() }.buttonStyle(PillButtonStyle(plain: true))
            }
            Text("Esc で閉じる").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 2)
    }
}

/// 「聞く」の答え。質問は小さく、答えは大きく。文字が流れ込む。
/// 期限が近い物。ポケットの上に 3 つまで。押すとその行へ。
struct UpcomingStrip: View {
    var model: PocketModel

    var body: some View {
        let entries = Upcoming.list(model.items)
        if !entries.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(entries, id: \.item.id) { entry in
                    Button {
                        model.selectedID = entry.item.id
                        model.scrollTarget = entry.item.id
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: entry.overdue ? "exclamationmark.circle.fill" : "clock")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(entry.overdue ? Color.orange : tossTeal)
                            Text(Wording.upcoming(entry))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(entry.overdue ? Color.orange : tossTeal)
                                .frame(minWidth: 64, alignment: .leading)
                            Text(entry.item.understanding?.title ?? entry.item.title)
                                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("期限が近い物")
        }
    }
}

struct AnswerCard: View {
    let answer: PocketModel.Answer
    var model: PocketModel

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "sparkle").font(.system(size: 10, weight: .semibold)).foregroundStyle(tossTeal)
                Text(answer.question).font(.system(size: 11)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                Spacer()
                if answer.done, !answer.text.isEmpty {
                    Button("コピー") { copyToPasteboard(answer.text); model.toast = "答えをコピーしました" }.buttonStyle(PillButtonStyle(plain: true))
                }
                Button { model.answer = nil } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }.buttonStyle(RoundIconButtonStyle())
                    .accessibilityLabel("答えを閉じる")
            }
            HStack(alignment: .top, spacing: 6) {
                Text(answer.text.isEmpty ? String(localized: "考えています…") : answer.text)
                    .font(.system(size: 13.5, weight: answer.text.isEmpty ? .regular : .medium))
                    .foregroundStyle(answer.text.isEmpty ? .white.opacity(0.5) : .white)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if !answer.done { Circle().fill(tossTeal).frame(width: 6, height: 6).padding(.top, 6).opacity(0.9) }
            }
        }
        .padding(.vertical, 9).padding(.horizontal, 12)
        .background(tossTeal.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(tossTeal.opacity(0.35)))
    }
}

/// 行。見出し（AI が読んだ要点）、事実のチップ、主ボタン 1 つ。依頼には返事の下書き。
struct PocketRow: View {
    let item: Item
    var model: PocketModel
    var isPast = false
    @State private var showMore = false

    private var understanding: Understanding? { item.understanding }
    private var thinking: Bool { model.thinkingIDs.contains(item.id) }
    private var headline: String { understanding?.title ?? item.title }
    private var split: (visible: [Destination], more: [Destination]) {
        Destinations.split(for: item.kind, suggested: understanding?.suggestedDestination, hasText: item.extractedText != nil, hasDue: understanding?.dueDate != nil)
    }
    private var primary: Destination? { split.visible.first }
    private var others: [Destination] { Array(split.visible.dropFirst()) + split.more }
    private var selected: Bool { model.selectedID == item.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                glyph
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline).font(.system(size: 13.5, weight: .semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        if item.pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(tossTeal) }
                        if let u = understanding {
                            Text(Wording.local(u.kind)).font(.system(size: 10, design: .monospaced)).foregroundStyle(tossTeal)
                        }
                        Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                    }
                }
                .frame(minWidth: 0)
                Spacer(minLength: 8)
                actions
            }
            if let u = understanding, !u.facts.isEmpty {
                HStack(spacing: 6) {
                    ForEach(Array(u.facts.enumerated()), id: \.offset) { _, f in FactChip(fact: f) }
                }
                .padding(.leading, 38)
            }
            if thinking {
                HStack(spacing: 6) {
                    Circle().fill(tossTeal).frame(width: 5, height: 5)
                    Text("読んでいます").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                }
                .padding(.leading, 38)
            }
            if let summary = understanding?.summary, !summary.isEmpty {
                Text(summary).font(.system(size: 12)).foregroundStyle(.white.opacity(0.85)).lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.leading, 38)
            }
            if let draft = understanding?.draft, !draft.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Rectangle().fill(tossTeal).frame(width: 2)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("返事の下書き").font(.system(size: 10, design: .monospaced)).foregroundStyle(tossTeal)
                        Text(draft).font(.system(size: 12.5)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    }
                    Spacer(minLength: 4)
                    Button("返事をコピー") { copyToPasteboard(draft); model.toast = "返事をコピーしました。⌘V で貼り付け" }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                }
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .padding(.leading, 38)
            }
            if let translated = item.translated {
                HStack(alignment: .top, spacing: 8) {
                    Text("訳").font(.system(size: 10, design: .monospaced)).foregroundStyle(tossTeal).padding(.top, 2)
                    Text(translated).font(.system(size: 12)).foregroundStyle(.white).lineLimit(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button("訳をコピー") { copyToPasteboard(translated); model.toast = "訳をコピーしました" }.buttonStyle(PillButtonStyle(plain: true))
                }
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .padding(.leading, 38)
            }
            if showMore, !isPast {
                HStack(spacing: 4) {
                    ForEach(others) { d in button(d, accent: false) }
                }
                .padding(.leading, 38)
            }
        }
        .padding(.vertical, 8).padding(.horizontal, 8)
        .background(.white.opacity(selected ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? tossTeal.opacity(0.8) : .clear, lineWidth: 1))
        .onDrag { dragProvider() }
        .onTapGesture { model.selectedID = item.id }
        .animation(.easeOut(duration: 0.2), value: understanding?.title)
    }

    private var subtitle: String {
        if understanding != nil, understanding?.title != item.title { return "\(item.title) · \(Wording.subtitle(item))" }
        return Wording.subtitle(item)
    }

    @ViewBuilder private var actions: some View {
        if isPast {
            HStack(spacing: 4) {
                Button("棚に戻す") { model.onBringBack?(item.id) }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                Button { model.press(Destinations.remove, on: item) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }.buttonStyle(RoundIconButtonStyle())
                    .accessibilityLabel("消す")
            }
            .fixedSize().layoutPriority(1)
        } else {
            HStack(spacing: 4) {
                if let primary { button(primary, accent: true) }
                Button { showMore.toggle() } label: { Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold)) }
                    .accessibilityLabel("ほかの行き先")
                    .buttonStyle(RoundIconButtonStyle())
                    .help("ほかの行き先")
            }
            .fixedSize().layoutPriority(1)
        }
    }

    private var glyph: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(glyphColor)
            .frame(width: 28, height: 28)
            .overlay(Text(glyphText).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(.white))
    }

    private var glyphText: String {
        switch item.kind {
        case .text: return "T"
        case .url: return "↗"
        case .image: return "IMG"
        case .file: return String(((item.path ?? item.title) as NSString).pathExtension.uppercased().prefix(3))
        }
    }

    private var glyphColor: Color {
        switch item.kind {
        case .text: return Color(red: 0.12, green: 0.50, blue: 0.55)
        case .url: return Color(red: 0.35, green: 0.25, blue: 0.75)
        case .image: return Color(red: 0.18, green: 0.50, blue: 0.84)
        case .file: return Color(red: 0.23, green: 0.54, blue: 0.36)
        }
    }

    private func button(_ d: Destination, accent: Bool) -> some View {
        let name = d.id == Destinations.pin.id && item.pinned ? String(localized: "ピンを外す") : (d.id == Destinations.translate.id && item.translated != nil ? String(localized: "訳をコピー") : Wording.local(d.name))
        return Button(name) { model.press(d, on: item) }.buttonStyle(PillButtonStyle(plain: false, accent: accent))
    }

    private func dragProvider() -> NSItemProvider {
        if item.path != nil {
            guard let path = FileAccess.prepare(item)?.path else { return NSItemProvider() }
            return NSItemProvider(contentsOf: URL(fileURLWithPath: path)) ?? NSItemProvider()
        }
        return NSItemProvider(object: (item.text ?? item.title) as NSString)
    }
}

/// 事実のチップ。ラベルは小さく青緑、値は白。
struct FactChip: View {
    let fact: Fact

    var body: some View {
        HStack(spacing: 5) {
            Text(Wording.local(fact.label)).font(.system(size: 9.5, weight: .medium, design: .monospaced)).foregroundStyle(tossTeal)
            Text(fact.value).font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(tossTeal.opacity(0.12), in: Capsule())
        .overlay(Capsule().stroke(tossTeal.opacity(0.35)))
    }
}

@MainActor
func copyToPasteboard(_ text: String) {
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.setString(text, forType: .string)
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
