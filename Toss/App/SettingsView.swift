import ServiceManagement
import SwiftUI
import TossCore

extension Notification.Name {
    static let tossCalibrateSlam = Notification.Name("tossCalibrateSlam")
    static let tossSlamCalibrated = Notification.Name("tossSlamCalibrated")
}

struct SettingsView: View {
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @AppStorage(SettingsKey.slamThreshold) private var slamThreshold: Double = 1.0
    @State private var calibrating = false
    @State private var tick = 0
    @AppStorage(SettingsKey.slam) private var slam: String = SlamSensitivity.medium.rawValue
    @AppStorage(SettingsKey.resident) private var resident: Bool = true
    @AppStorage(SettingsKey.glyphs) private var glyphs: Bool = true
    @AppStorage(SettingsKey.sound) private var sound: Bool = true
    @AppStorage(SettingsKey.haptics) private var haptics: Bool = true
    @AppStorage(SettingsKey.swipe) private var swipe: Bool = true

    var body: some View {
        Form {
            LabeledContent("開くキー") { HotKeyRecorderView() }
            LabeledContent("先頭をコピー") { Text("⌃ ⌥ V").monospaced() }
            LabeledContent("最後のウインドウを戻す") { Text("⌃ ⌥ ⇧ Space").monospaced() }
            Picker("マウスで叩く", selection: $slam) {
                Text("オン").tag(SlamSensitivity.medium.rawValue)
                Text("オフ").tag(SlamSensitivity.off.rawValue)
            }
            .pickerStyle(.segmented)
            if slam == SlamSensitivity.medium.rawValue {
                LabeledContent("叩く速さ") {
                    HStack {
                        Text(String(format: "%.2f pt/ms", slamThreshold)).monospaced().foregroundStyle(.secondary)
                        Button(calibrating ? "ノッチを 3 回叩いてください…" : "3 回叩いて決める") {
                            calibrating = true
                            NotificationCenter.default.post(name: .tossCalibrateSlam, object: nil)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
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
            Section("記録（端末の中だけ）") {
                ForEach(Metrics.Key.allCases, id: \.rawValue) { key in
                    LabeledContent(key.label) {
                        Text("今日 \(Metrics.count(key)) · 7 日 \(Metrics.week(key))").monospaced().foregroundStyle(.secondary)
                    }
                }
                let presses = Metrics.week(.presses), throws_ = Metrics.week(.throws_)
                if throws_ > 0 {
                    LabeledContent("行き先を押した割合") { Text("\(presses * 100 / max(1, throws_)) %").monospaced().foregroundStyle(.secondary) }
                }
            }
            .id(tick)
        }
        .onReceive(NotificationCenter.default.publisher(for: .tossSlamCalibrated)) { _ in calibrating = false }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in tick += 1 }
        .formStyle(.grouped)
        .frame(width: 360)
        .padding(.vertical, 8)
    }
}
