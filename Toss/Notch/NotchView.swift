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
                .overlay(alignment: .bottom) { if model.residentVisible { ResidentView(model: model) } }
                .overlay { NotchShape(radius: 14, fillet: model.hasNotch ? Self.fillet : 0).stroke(haloColor, lineWidth: 2).shadow(color: haloColor, radius: 5) }
                .frame(width: bodyWidth + (model.hasNotch ? Self.fillet * 2 : 0), height: bodyHeight)
                .scaleEffect(model.gulpScale, anchor: .top)
                .scaleEffect(pressScale, anchor: .top)
                .animation(.spring(duration: 0.35, bounce: 0.25), value: bodyWidth)
                .animation(.spring(duration: 0.28, bounce: 0.35), value: bodyHeight)
                .animation(.spring(duration: 0.18, bounce: 0.3), value: model.pressed)
                .animation(.easeOut(duration: 0.45), value: haloKey)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true), value: model.thinking > 0)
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
        case .thinking: return Color(red: 0.30, green: 0.78, blue: 0.83)
        case .mic: return Color(red: 0.20, green: 0.82, blue: 0.35)
        case .none:
            if model.hovering { return Color.white.opacity(0.9) }
            return model.dragging ? Color.white.opacity(0.5) : .clear
        }
    }

    private var wings: some View {
        HStack(spacing: 0) {
            WingGlyph(kind: .text, count: model.textCount, bump: model.countBump)
                .frame(width: model.wingWidth, height: model.hardwareHeight)
            Spacer().frame(width: model.hardwareWidth)
            WingGlyph(kind: .file, count: model.fileCount, bump: model.countBump)
                .frame(width: model.wingWidth, height: model.hardwareHeight)
        }
        .opacity(model.hasItems && model.showGlyphs ? 1 : 0)
    }
}

/// 翼のグリフ。T と数、書類と数。文字は数字だけ。
struct WingGlyph: View {
    enum Kind { case text, file }
    let kind: Kind
    let count: Int
    var bump = false

    var body: some View {
        HStack(spacing: 4) {
            switch kind {
            case .text:
                RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.62), lineWidth: 1.3)
                    .frame(width: 12, height: 12)
                    .overlay(Text("T").font(.system(size: 8, weight: .bold)).foregroundStyle(.white.opacity(0.62)))
            case .file:
                RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.62)).frame(width: 9, height: 12)
            }
            Text("\(count)").font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(count)))
        }
        .scaleEffect(bump ? 1.3 : 1)
        .animation(.spring(duration: 0.3, bounce: 0.5), value: bump)
        .animation(.spring(duration: 0.3, bounce: 0.3), value: count)
        .opacity(count > 0 ? 1 : 0)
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

/// 住人ノム。少し明るい黒の体と、大きな目が 2 つ。それだけ。
struct ResidentView: View {
    var model: NotchModel

    var body: some View {
        ZStack {
            UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12))
                .frame(width: 56, height: 24)
            HStack(spacing: 14) {
                eye
                eye
            }
            .offset(y: -1)
        }
        .frame(height: NotchGeometry.residentHeight)
        .transition(.opacity)
    }

    private var eye: some View {
        ZStack {
            Ellipse().fill(.white).frame(width: 16, height: model.residentMood == .munch ? 3 : 14)
                .scaleEffect(model.dragging ? 1.15 : 1)
            if model.residentMood != .munch {
                Circle().fill(Color(red: 0.11, green: 0.11, blue: 0.14)).frame(width: 8, height: 8)
                    .overlay(alignment: .topLeading) { Circle().fill(.white).frame(width: 2.8, height: 2.8).offset(x: 1.2, y: 1.2) }
                    .offset(x: model.pupil.x, y: model.residentMood == .think ? -2.5 : model.pupil.y)
            }
        }
        .animation(.easeOut(duration: 0.12), value: model.residentMood)
    }
}
