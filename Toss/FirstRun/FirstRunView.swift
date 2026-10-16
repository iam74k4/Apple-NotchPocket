import SwiftUI
import TossCore

/// 初回の 30 秒。案内は 1 枚だけ。投げる文がその場にあり、つまんで上のノッチへ投げると消える。二度と出ない。
struct FirstRunView: View {
    /// 最初に投げてもらう文。誰が何をするかがはっきりした頼み（読んだ見出しと返事の下書きが取り違えにくい）。
    /// 英語は別の文（返事の下書きが一番まっすぐ出る物を、実機で比べて選んだ）
    static var sentence: String { String(localized: "佐藤です。来週の打ち合わせ、木曜の 15 時からでも大丈夫ですか？") }
    static let size = CGSize(width: 360, height: 258)

    @AppStorage(SettingsKey.resident) private var resident: Bool = true
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("まず、この文をノッチへ投げてみてください")
                .font(.system(size: 13.5, weight: .semibold))
            Text(Self.sentence)
                .font(.system(size: 12.5))
                .foregroundStyle(Color(red: 0.11, green: 0.11, blue: 0.12))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(Color(red: 0.71, green: 0.84, blue: 1.0), in: RoundedRectangle(cornerRadius: 7))
                .onDrag { NSItemProvider(object: Self.sentence as NSString) }
            Text("つまんで、上の黒い切り欠きへ。Mac が読んで、返事の下書きが「やること」に並びます。この案内は二度と出ません。")
                .font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.62))
                .fixedSize(horizontal: false, vertical: true)
            Divider().overlay(.white.opacity(0.12))
            HStack {
                Text("開くキー").font(.system(size: 12))
                Spacer()
                Text("⌃ ⌥ Space").font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.85))
            }
            HStack {
                Text("コピーした物を投げる").font(.system(size: 12))
                Spacer()
                Text("⌃ ⌥ T").font(.system(size: 12, design: .monospaced)).foregroundStyle(.white.opacity(0.85))
            }
            Toggle(isOn: $resident) {
                Text("住人（10 分放置するとノッチの下から覗きます）").font(.system(size: 12))
            }
            .toggleStyle(.switch).controlSize(.small)
            HStack {
                Text("権限は何も求めません").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.4))
                Spacer()
                Button("閉じる") { onClose() }.buttonStyle(PillButtonStyle(plain: true))
            }
        }
        .padding(14)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.13)))
        .colorScheme(.dark)
    }
}
