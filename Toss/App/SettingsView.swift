import ServiceManagement
import SwiftUI
import TossCore

struct SettingsView: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @AppStorage(SettingsKey.slam) private var slam: String = SlamSensitivity.medium.rawValue
    @AppStorage(SettingsKey.resident) private var resident: Bool = true
    @AppStorage(SettingsKey.glyphs) private var glyphs: Bool = true
    @AppStorage(SettingsKey.sound) private var sound: Bool = true
    @AppStorage(SettingsKey.haptics) private var haptics: Bool = true
    @AppStorage(SettingsKey.swipe) private var swipe: Bool = true

    var body: some View {
        Form {
            LabeledContent("開くキー") { Text("⌃ ⌥ Space").monospaced() }
            LabeledContent("先頭をコピー") { Text("⌃ ⌥ V").monospaced() }
            Picker("マウスで叩く", selection: $slam) {
                Text("中").tag(SlamSensitivity.medium.rawValue)
                Text("オフ").tag(SlamSensitivity.off.rawValue)
            }
            .pickerStyle(.segmented)
            Toggle("ノッチの上で二本指で引いて開く", isOn: $swipe)
            Toggle("翼のグリフ", isOn: $glyphs)
            Toggle("呑み込む音", isOn: $sound)
            Toggle("トラックパッドの触覚", isOn: $haptics)
            Toggle("住人（ノム）", isOn: $resident)
            Toggle("ログイン時に起動", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        launchError = nil
                    } catch {
                        launchError = "登録できませんでした。署名したビルドで試してください"
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            if let launchError {
                Text(launchError).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 360)
        .padding(.vertical, 8)
    }
}
