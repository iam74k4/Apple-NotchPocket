import SwiftUI
import TossCore
import UniformTypeIdentifiers

/// 1 項目 1 行、新しい物が上。行き先は 3 つまで、残りは「その他」。理解カードは上に 1 行。
struct PocketView: View {
    var model: PocketModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("POCKET").font(.system(size: 10.5, weight: .medium, design: .monospaced)).tracking(1.5).foregroundStyle(.white.opacity(0.62))
                Text("\(model.items.count)").font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                if model.pastCount > 0 {
                    Button(model.showPast ? "過去 \(model.pastCount) を閉じる" : "過去 \(model.pastCount)") { model.showPast.toggle() }
                        .buttonStyle(PillButtonStyle(plain: true))
                }
                Spacer()
                SettingsLink { Image(systemName: "gearshape").font(.system(size: 11, weight: .semibold)) }
                    .buttonStyle(RoundIconButtonStyle())
                Button { model.onClose?() } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(RoundIconButtonStyle())
            }
            .padding(.horizontal, 4)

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
                            HStack(spacing: 4) {
                                Button("戻す") { model.onRestoreWindow?(w.id) }.buttonStyle(PillButtonStyle(plain: false, accent: true))
                                Button("閉じる") { model.onCloseWindow?(w.id) }.buttonStyle(PillButtonStyle(plain: true))
                            }
                        }
                        .padding(.vertical, 7).padding(.horizontal, 8)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            if model.items.isEmpty && model.windows.isEmpty {
                Text("まだ空です。\n机の上の物を投げてください。壁には投げないでください。")
                    .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.62))
                    .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 14)
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(model.items) { item in
                            PocketRow(item: item, model: model)
                        }
                        if model.showPast {
                            Text("過去 · 30 日で消える").font(.system(size: 10.5, design: .monospaced)).tracking(1).foregroundStyle(.white.opacity(0.5))
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).padding(.leading, 4)
                            ForEach(model.pastItems) { item in
                                PocketRow(item: item, model: model, isPast: true)
                            }
                        }
                    }
                }
                .frame(maxHeight: PocketModel.maxHeight - 110)
            }

            HStack {
                TranslationRunner(model: model)
                Text(model.toast ?? "").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Color(red: 0.30, green: 0.78, blue: 0.83)).lineLimit(1)
                Spacer()
                if model.windows.count > 1 {
                    Button("全部戻す") { model.onRestoreAll?() }.buttonStyle(PillButtonStyle(plain: true))
                }
                Text("Esc で閉じる").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
            }
            .padding(.top, 4)
            .padding(.horizontal, 2)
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
}

struct PocketRow: View {
    let item: Item
    var model: PocketModel
    var isPast = false

    private var destinations: (visible: [Destination], more: [Destination]) {
        Destinations.split(for: item.kind, suggested: item.understanding?.suggestedDestination, hasText: item.extractedText != nil)
    }

    var body: some View {
        let split = destinations
        let expanded = model.expanded.contains(item.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                glyph
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        if item.pinned { Image(systemName: "pin.fill").font(.system(size: 9)).foregroundStyle(Color(red: 0.30, green: 0.78, blue: 0.83)) }
                        Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                    }
                    Text(item.subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.62)).lineLimit(1)
                }
                .frame(minWidth: 0)
                Spacer(minLength: 8)
                if isPast {
                    HStack(spacing: 4) {
                        Button("棚に戻す") { model.onBringBack?(item.id) }.buttonStyle(PillButtonStyle(plain: false))
                        Button("消す") { model.press(Destinations.remove, on: item) }.buttonStyle(PillButtonStyle(plain: true))
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(split.visible) { d in button(d, suggested: d.id == item.understanding?.suggestedDestination) }
                        if !split.more.isEmpty {
                            Button(expanded ? "閉じる" : "その他 \(split.more.count)") { toggleExpanded() }
                                .buttonStyle(PillButtonStyle(plain: true))
                        }
                    }
                    .fixedSize()
                    .layoutPriority(1)
                }
            }
            if expanded {
                HStack(spacing: 4) {
                    ForEach(split.more) { d in button(d, suggested: false) }
                }
                .padding(.leading, 38)
            }
            if let translated = item.translated {
                HStack(alignment: .top, spacing: 8) {
                    Text("訳").font(.system(size: 10, design: .monospaced)).tracking(0.8).foregroundStyle(Color(red: 0.30, green: 0.78, blue: 0.83)).padding(.top, 2)
                    Text(translated).font(.system(size: 12)).foregroundStyle(.white).lineLimit(3).textSelection(.enabled)
                    Spacer(minLength: 4)
                    Button("訳をコピー") { copy(translated) }.buttonStyle(PillButtonStyle(plain: true))
                }
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .padding(.leading, 38)
            }
            if let u = item.understanding, u.draft != nil || u.title != item.title {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(u.kind).font(.system(size: 10, design: .monospaced)).tracking(0.8).foregroundStyle(Color(red: 0.30, green: 0.78, blue: 0.83))
                        if u.title != item.title {
                            Text(u.title).font(.system(size: 12)).foregroundStyle(.white.opacity(0.88)).lineLimit(1)
                        }
                    }
                    if let draft = u.draft, !draft.isEmpty {
                        Text(draft).font(.system(size: 12)).foregroundStyle(.white).lineLimit(2)
                    }
                }
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .leading) { Rectangle().fill(Color(red: 0.30, green: 0.78, blue: 0.83)).frame(width: 2) }
                .padding(.leading, 38)
            }
        }
        .padding(.vertical, 7).padding(.horizontal, 8)
        .background(.white.opacity(model.selectedID == item.id ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(model.selectedID == item.id ? Color(red: 0.30, green: 0.78, blue: 0.83).opacity(0.8) : .clear, lineWidth: 1))
        .onDrag { dragProvider() }
        .onTapGesture { model.selectedID = item.id }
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

    private func button(_ d: Destination, suggested: Bool) -> some View {
        Button(d.id == Destinations.pin.id && item.pinned ? "ピンを外す" : d.name) { model.press(d, on: item) }
            .buttonStyle(PillButtonStyle(plain: false, accent: suggested))
    }

    private func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        model.toast = "訳をコピーしました"
    }

    private func toggleExpanded() {
        if model.expanded.contains(item.id) { model.expanded.remove(item.id) } else { model.expanded.insert(item.id) }
    }

    private func dragProvider() -> NSItemProvider {
        if let path = item.path {
            return NSItemProvider(contentsOf: URL(fileURLWithPath: path)) ?? NSItemProvider()
        }
        return NSItemProvider(object: (item.text ?? item.title) as NSString)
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
            .foregroundStyle(accent ? Color(red: 0.02, green: 0.16, blue: 0.17) : (plain ? .white.opacity(0.62) : .white))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(accent ? Color(red: 0.30, green: 0.78, blue: 0.83) : (plain ? .clear : .white.opacity(0.12)), in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
