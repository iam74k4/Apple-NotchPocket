import SwiftUI
import TossCore

struct SettingsView: View {
    @AppStorage(SettingsKey.slam) private var slam: String = SlamSensitivity.medium.rawValue
    @AppStorage(SettingsKey.resident) private var resident: Bool = true
    @AppStorage(SettingsKey.glyphs) private var glyphs: Bool = true
    @AppStorage(SettingsKey.sound) private var sound: Bool = true
    @AppStorage(SettingsKey.haptics) private var haptics: Bool = true

    var body: some View {
        Form {
            LabeledContent("開くキー") { Text("⌃ ⌥ Space").monospaced() }
            LabeledContent("先頭をコピー") { Text("⌃ ⌥ V").monospaced() }
            Picker("マウスで叩く", selection: $slam) {
                Text("中").tag(SlamSensitivity.medium.rawValue)
                Text("オフ").tag(SlamSensitivity.off.rawValue)
            }
            .pickerStyle(.segmented)
            Toggle("翼のグリフ", isOn: $glyphs)
            Toggle("呑み込む音", isOn: $sound)
            Toggle("トラックパッドの触覚", isOn: $haptics)
            Toggle("住人（ノム）", isOn: $resident)
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .padding(.vertical, 8)
    }
}
