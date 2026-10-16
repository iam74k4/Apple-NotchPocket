import SwiftUI

/// ノッチの黒い形、翼のグリフ、縁の光、住人。島は伸びない。
struct NotchView: View {
    var model: NotchModel
    /// 上の角の内側への丸み。実機のノッチと同じ曲がり方で、メニューバーに溶ける。
    static let fillet: CGFloat = 8

    private var bodyWidth: CGFloat {
        model.hardwareWidth + (model.hasItems ? model.wingWidth * 2 : 0)
    }
    private var bodyHeight: CGFloat {
        model.hardwareHeight + (model.residentVisible ? NotchGeometry.residentHeight : 0) + (model.hovering ? 8 : 0)
    }
    private var pressScale: CGFloat { model.pressed ? 0.96 : 1 }

    var body: some View {
        ZStack(alignment: .top) {
            NotchShape(radius: 14, fillet: model.hasNotch ? Self.fillet : 0)
                .fill(model.hasNotch ? Color.black : Color.black.opacity(0.45))
                .overlay(alignment: .top) { wings.padding(.horizontal, model.hasNotch ? Self.fillet : 0) }
                .overlay(alignment: .bottom) { if model.residentVisible && !model.menuBarHidden { ResidentView(model: model) } }
                .overlay {
                    // 縁の光は、形を囲む枠ではなく、下の縁からにじむ光。実機のノッチの上辺は画面の端で、縁は無い。
                    // 読んでいる間だけ、呼吸する部品を重ねる。終われば部品ごと消えるので、繰り返しのアニメーションも止まる
                    if model.halo == .thinking {
                        ThinkingHalo(fillet: model.hasNotch ? Self.fillet : 0, color: haloColor)
                    } else {
                        UnderGlow(fillet: model.hasNotch ? Self.fillet : 0, color: haloColor)
                    }
                }
                .frame(width: bodyWidth + (model.hasNotch ? Self.fillet * 2 : 0), height: bodyHeight)
                .scaleEffect(model.gulpScale, anchor: .top)
                .scaleEffect(pressScale, anchor: .top)
                .animation(.spring(duration: 0.35, bounce: 0.25), value: bodyWidth)
                .animation(.spring(duration: 0.28, bounce: 0.35), value: bodyHeight)
                .animation(.spring(duration: 0.18, bounce: 0.3), value: model.pressed)
                .animation(.easeOut(duration: 0.45), value: haloKey)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// 下の縁からにじむ光。側面は上に向かって消え、上辺には光らない。
    struct UnderGlow: View {
        var fillet: CGFloat
        var color: Color
        var radius: CGFloat = 14

        var body: some View {
            GeometryReader { geo in
                let rect = CGRect(origin: .zero, size: geo.size)
                let edge = Self.bottomEdge(rect, fillet: fillet, radius: radius)
                ZStack {
                    edge.stroke(color.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    edge.stroke(color.opacity(0.55), style: StrokeStyle(lineWidth: 6, lineCap: .round)).blur(radius: 6)
                    edge.stroke(color.opacity(0.35), style: StrokeStyle(lineWidth: 14, lineCap: .round)).blur(radius: 14)
                }
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.25), .init(color: .white, location: 0.7), .init(color: .white, location: 1)],
                                     startPoint: .top, endPoint: .bottom).padding(-20))
            }
            .allowsHitTesting(false)
        }

        /// 左の縁を下りて、下の角を回り、右の縁を上がる。上辺は含めない。
        static func bottomEdge(_ rect: CGRect, fillet f: CGFloat, radius: CGFloat) -> Path {
            var p = Path()
            let left = rect.minX + f, right = rect.maxX - f
            let r = min(radius, rect.height / 2, (right - left) / 2)
            p.move(to: CGPoint(x: left, y: rect.minY + f))
            p.addLine(to: CGPoint(x: left, y: rect.maxY - r))
            p.addArc(center: CGPoint(x: left + r, y: rect.maxY - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: right - r, y: rect.maxY))
            p.addArc(center: CGPoint(x: right - r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
            p.addLine(to: CGPoint(x: right, y: rect.minY + f))
            return p
        }
    }

    /// 読んでいる間の青緑の呼吸。この部品がある間だけ動く。
    struct ThinkingHalo: View {
        let fillet: CGFloat
        let color: Color
        @State private var dim = false

        var body: some View {
            UnderGlow(fillet: fillet, color: color)
                .opacity(dim ? 0.35 : 1)
                .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: dim)
                .onAppear { dim = true }
        }
    }

    /// 光の切り替えをなめらかにするための鍵
    private var haloKey: Int {
        switch model.halo {
        case .flash: return 1
        case .thinking: return 2
        case .mic: return 3
        case .none: return model.hovering ? 4 : (model.dragging ? 5 : 0)
        }
    }

    private var haloColor: Color {
        switch model.halo {
        case .flash: return .white
        case .thinking: return model.menuBarHidden ? .clear : Color(red: 0.30, green: 0.78, blue: 0.83)
        case .mic: return model.menuBarHidden ? .clear : Color(red: 0.20, green: 0.82, blue: 0.35)
        case .none:
            if model.hovering { return Color.white.opacity(0.9) }
            return model.dragging ? Color.white.opacity(0.32) : .clear
        }
    }

    /// 左はウインドウのタブ（無ければ「中に何かある」の tray）、右は「やること」の数だけ。
    /// 設定で翼のグリフを切っても、仕舞ったウインドウのタブは出す（ほかに戻す場所が無い）
    private var wings: some View {
        let dim = model.menuBarHidden ? 0.4 : 1.0
        return HStack(spacing: 0) {
            Group {
                if !model.tabs.isEmpty {
                    WingTabs(tabs: model.tabs, onRestore: model.onRestoreTab, onClose: model.onCloseTab, onRestoreAll: model.onRestoreAllTabs)
                        .opacity(dim)
                } else if model.itemCount > 0 {
                    Image(systemName: "tray.full").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                        .accessibilityHidden(true)
                        .opacity(model.showGlyphs ? dim : 0)
                }
            }
            .frame(width: model.wingWidth, height: model.hardwareHeight)
            Spacer().frame(width: model.hardwareWidth)
            WingCount(count: model.todoCount, overdue: model.overdue, bump: model.countBump)
                .frame(width: model.wingWidth, height: model.hardwareHeight)
                .opacity(model.showGlyphs ? dim : 0)
        }
        .opacity(model.hasItems ? 1 : 0)
    }
}

/// 左の翼のタブ。仕舞ったウインドウのアプリのアイコン。クリックで戻す、右クリックで戻す・閉じる。3 枚を超えたら「+N」で全部戻す。
struct WingTabs: View {
    let tabs: [NotchModel.Tab]
    var onRestore: ((CGWindowID) -> Void)?
    var onClose: ((CGWindowID) -> Void)?
    var onRestoreAll: (() -> Void)?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(tabs.prefix(3)) { tab in
                Button { onRestore?(tab.id) } label: {
                    Group {
                        if let icon = tab.icon {
                            Image(nsImage: icon).resizable().interpolation(.high)
                        } else {
                            RoundedRectangle(cornerRadius: 4).fill(Color(red: 0.11, green: 0.44, blue: 0.94))
                        }
                    }
                    .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .help(String(localized: "\(tab.name) を戻す"))
                .contextMenu {
                    Button("戻す") { onRestore?(tab.id) }
                    Button("閉じる") { onClose?(tab.id) }
                }
                .accessibilityLabel(String(localized: "\(tab.name) を戻す"))
            }
            if tabs.count > 3 {
                // 押すと全部戻す。右クリックで、隠れている 4 つ目からを 1 つずつ戻す・閉じる
                Button { onRestoreAll?() } label: {
                    Text("+\(tabs.count - 3)").font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("全部戻す")
                .contextMenu {
                    ForEach(tabs.dropFirst(3)) { tab in
                        Menu(tab.name) {
                            Button("戻す") { onRestore?(tab.id) }
                            Button("閉じる") { onClose?(tab.id) }
                        }
                    }
                    Divider()
                    Button("全部戻す") { onRestoreAll?() }
                }
            }
        }
    }
}

/// 右の翼の数字。「やること」の数。グリフも地も無い白い数字だけ。期限を過ぎた物があればオレンジ。0 なら出さない。
struct WingCount: View {
    let count: Int
    var overdue = false
    var bump = false

    var body: some View {
        Text("\(count)")
            .font(.system(size: 11, weight: .medium)).monospacedDigit()
            .foregroundStyle(overdue ? Color.orange : .white)
            .contentTransition(.numericText(value: Double(count)))
            .scaleEffect(bump ? 1.3 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: bump)
            .animation(.spring(duration: 0.3, bounce: 0.3), value: count)
            .opacity(count > 0 ? 1 : 0)
            .animation(.easeOut(duration: 0.3), value: overdue)
            .accessibilityLabel(overdue ? String(localized: "やること \(count) 件、期限切れあり") : String(localized: "やること \(count) 件"))
    }
}

/// 黒い形。上の角は外へ向かって内側に曲がり（実機の切り欠きと同じ）、下の角は丸い。
/// rect は左右に fillet の分だけ広く、本体はその内側。
struct NotchShape: Shape {
    var radius: CGFloat
    var fillet: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let f = fillet
        let left = rect.minX + f, right = rect.maxX - f
        let r = min(radius, rect.height / 2, (right - left) / 2)
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        if f > 0 {
            // 左上: (minX, minY) から (left, minY + f) へ、外側に膨らむ四分円
            p.addArc(center: CGPoint(x: rect.minX, y: rect.minY + f), radius: f, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        }
        p.addLine(to: CGPoint(x: left, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: left + r, y: rect.maxY - r), radius: r, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        p.addLine(to: CGPoint(x: right - r, y: rect.maxY))
        p.addArc(center: CGPoint(x: right - r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        p.addLine(to: CGPoint(x: right, y: rect.minY + f))
        if f > 0 {
            p.addArc(center: CGPoint(x: rect.maxX, y: rect.minY + f), radius: f, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}

/// 住人ノム。少し明るい黒の体と、大きな目が 2 つ。それだけ。表情は目の形だけで作る。
struct ResidentView: View {
    var model: NotchModel
    @State private var bob = false

    private var mood: NotchModel.Mood {
        if model.residentMood != .idle { return model.residentMood }
        return model.restingMood
    }

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                .frame(width: 56, height: 24)
                .scaleEffect(mood == .munch ? CGSize(width: 1.06, height: 0.9) : CGSize(width: 1, height: 1), anchor: .top)
            HStack(spacing: 14) {
                NomuEye(mood: mood, pupil: model.pupil, blink: model.blink)
                NomuEye(mood: mood, pupil: model.pupil, blink: model.blink)
            }
            .offset(y: -1)
        }
        .frame(height: NotchGeometry.residentHeight)
        .offset(y: mood == .happy ? -5 : (bob ? -1.5 : 0))
        // 揺れは出てきたときの数回だけ。ずっと揺らすと、誰も見ていなくても描き続けて電池を使う。そのあとはまばたきだけ
        .animation(mood == .happy ? .spring(duration: 0.32, bounce: 0.6).repeatCount(3, autoreverses: true) : .easeInOut(duration: mood == .sleep ? 2.2 : 1.3).repeatCount(5, autoreverses: true), value: bob)
        .animation(.spring(duration: 0.25, bounce: 0.3), value: mood)
        .onAppear { bob = true }
        .transition(.opacity)
    }
}

/// 目 1 つ。閉じる（線）、弧（うれしい・もぐもぐ）、半分（眠い）、大きく（びっくり）、瞳が回る（目を回す）。
struct NomuEye: View {
    var mood: NotchModel.Mood
    var pupil: CGPoint
    var blink: Bool
    @State private var orbit = 0.0

    private var closed: Bool { mood == .sleep || blink }
    private var arc: Bool { mood == .happy || mood == .munch }

    var body: some View {
        ZStack {
            if arc {
                EyeArc().stroke(.white, style: StrokeStyle(lineWidth: 2.2, lineCap: .round)).frame(width: 16, height: 7)
            } else {
                Ellipse().fill(.white).frame(width: 16, height: closed ? 2 : 14)
                if !closed {
                    Circle().fill(Color(red: 0.11, green: 0.11, blue: 0.14)).frame(width: 8, height: 8)
                        .overlay(alignment: .topLeading) { Circle().fill(.white).frame(width: 2.8, height: 2.8).offset(x: 1.2, y: 1.2) }
                        .scaleEffect(mood == .surprised ? 0.75 : 1)
                        .offset(pupilOffset)
                    if mood == .sleepy {
                        Ellipse().fill(Color(red: 0.08, green: 0.09, blue: 0.12)).frame(width: 18, height: 14).offset(y: -7.5)
                    }
                }
            }
        }
        .frame(width: 16, height: 14)
        .scaleEffect(mood == .surprised ? 1.15 : 1)
        .animation(.easeOut(duration: 0.12), value: mood)
        .animation(.easeOut(duration: 0.06), value: blink)
        .onChange(of: mood) { _, new in
            if new == .dizzy { orbit = 0; withAnimation(.linear(duration: 1.5)) { orbit = 3 } }
        }
    }

    private var pupilOffset: CGSize {
        switch mood {
        case .think: return CGSize(width: 2, height: -2.5)
        case .dizzy:
            let a = orbit * 2 * .pi
            return CGSize(width: cos(a) * 2.5, height: sin(a) * 2.5)
        default: return CGSize(width: pupil.x, height: pupil.y)
        }
    }
}

/// 上に膨らむ弧。うれしいときの目。
struct EyeArc: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.6))
        return p
    }
}
