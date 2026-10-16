import ServiceManagement
import StoreKit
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
    @State private var licenseKey = ""
    @State private var licenseError: String?
    private var license: LicenseManager { LicenseManager.shared }

    /// システム設定の「ログイン項目と機能拡張」→「共有」
    static func openSharingSettings() {
        let deep = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences?extensionPointIdentifier=com.apple.share-services")!
        if !NSWorkspace.shared.open(deep) {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!)
        }
    }

    var body: some View {
        Form {
            LabeledContent("開くキー") { HotKeyRecorderView() }
            LabeledContent("コピーした物を投げる") { Text("⌃ ⌥ T").monospaced() }
            LabeledContent("先頭をコピー") { Text("⌃ ⌥ V").monospaced() }
            LabeledContent("最後のウインドウを戻す") { Text("⌃ ⌥ ⇧ Space").monospaced() }
            Text("ドラッグしにくい場所からは、右クリック →「サービス」→「NotchPocket に投げる」でも投げられます。")
                .font(.caption).foregroundStyle(.secondary)
            // 共有メニューの拡張は、ほかのアプリの拡張と同じく、最初はオフ。システム設定の「共有」でオンにする
            LabeledContent("共有メニュー") {
                Button("共有の設定を開く") { Self.openSharingSettings() }.buttonStyle(.bordered)
            }
            Text("Safari のページやメールの文を「共有」→「NotchPocket」で投げられます。最初に、システム設定の「共有」で NotchPocket をオンにしてください。")
                .font(.caption).foregroundStyle(.secondary)
            Picker("マウスで叩く", selection: $slam) {
                Text("オン").tag(SlamSensitivity.medium.rawValue)
                Text("オフ").tag(SlamSensitivity.off.rawValue)
            }
            .pickerStyle(.segmented)
            if slam == SlamSensitivity.medium.rawValue {
                LabeledContent("叩く速さ") {
                    HStack {
                        Text(String(format: "%.2f pt/ms", slamThreshold)).monospaced().foregroundStyle(.secondary)
                        Button(calibrating ? String(localized: "ノッチを 3 回叩いてください…") : String(localized: "3 回叩いて決める")) {
                            calibrating = true
                            NotificationCenter.default.post(name: .tossCalibrateSlam, object: nil)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            Toggle("ノッチの上で二本指で引いて開く", isOn: $swipe)
            Toggle("ノッチの横に、やることの数を出す", isOn: $glyphs)
            Toggle("呑み込む音", isOn: $sound)
            Toggle("トラックパッドの触覚", isOn: $haptics)
            Toggle("住人（ノム）", isOn: $resident)
            Toggle("ログイン時に起動", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do {
                        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        launchError = nil
                    } catch {
                        launchError = String(localized: "登録できませんでした。署名したビルドで試してください")
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }
            if let launchError {
                Text(launchError).font(.caption).foregroundStyle(.secondary)
            }
            Section("ライセンス") {
                LabeledContent("状態") { Text(license.label).foregroundStyle(.secondary) }
                if LicenseManager.usesAppStore {
                    AppStoreLicenseRows(license: license)
                } else if case .licensed = license.state {
                    Button("鍵を外す") { license.deactivate() }.buttonStyle(.bordered)
                } else {
                    TextField("TOSS1.… の鍵を貼る", text: $licenseKey)
                        .textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced))
                        .onSubmit(activate)
                    HStack {
                        Button("有効にする", action: activate).buttonStyle(.borderedProminent).disabled(licenseKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Text("買い切り 1,800 円。14 日はすべて使えます").font(.caption).foregroundStyle(.secondary)
                    }
                    if let licenseError { Text(licenseError).font(.caption).foregroundStyle(.red) }
                }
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
            Section("2 週間の判定（直近 14 日）") {
                let v = Metrics.verdict()
                LabeledContent("使った日") { Text("\(v.days) / 14 日").monospaced().foregroundStyle(.secondary) }
                LabeledContent("1 日に投げた回数") {
                    Text("\(String(format: "%.1f", v.throwsPerDay)) 回 \(v.throwsOK ? "✓" : String(localized: "（線は 5 回）"))").monospaced()
                        .foregroundStyle(v.throwsOK ? Color.accentColor : .secondary)
                }
                LabeledContent("行き先を押した割合") {
                    Text("\(Int(v.pressRate * 100)) % \(v.pressOK ? "✓" : String(localized: "（線は 3 割）"))").monospaced()
                        .foregroundStyle(v.pressOK ? Color.accentColor : .secondary)
                }
                Text("どちらかが線を越えれば、毎日使う道具になっている目安です。数はこの Mac の中だけにあります。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .id(tick)
        }
        .onReceive(NotificationCenter.default.publisher(for: .tossSlamCalibrated)) { _ in calibrating = false }
        .onAppear { license.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in tick += 1 }
        .formStyle(.grouped)
        .frame(width: 360)
        .padding(.vertical, 8)
    }

    private func activate() {
        do {
            try license.activate(licenseKey)
            licenseKey = ""
            licenseError = nil
        } catch LicenseError.badSignature {
            licenseError = String(localized: "この鍵は合いません。買ったときのメールから、そのまま貼ってください")
        } catch {
            licenseError = String(localized: "鍵の形が違います。TOSS1. で始まる 1 行です")
        }
    }
}


/// App Store 版のライセンス欄。試用を始める（0 円）、購入する、購入を復元。値段は App Store から。
struct AppStoreLicenseRows: View {
    let license: LicenseManager
    @State private var products: [Product] = []
    @State private var busy = false
    @State private var message: String?

    var body: some View {
        Group {
            if case .licensed = license.state {
                Text("購入済みです。ありがとうございます").font(.caption).foregroundStyle(.secondary)
            } else {
                HStack {
                    if case .notStarted = license.state, let trial = products.first(where: { $0.id == AppStorePurchases.trialID }) {
                        Button("試用を始める（\(trial.displayPrice)）") { buy(trial.id) }.buttonStyle(.bordered)
                    }
                    if let full = products.first(where: { $0.id == AppStorePurchases.fullID }) {
                        Button("購入する（\(full.displayPrice)）") { buy(full.id) }.buttonStyle(.borderedProminent)
                    }
                }
                .disabled(busy)
                // 試用の前に、何が無料で、終わると何が止まり、続けるといくらかを示す（審査ガイドライン 3.1.1）
                if case .notStarted = license.state, let full = products.first(where: { $0.id == AppStorePurchases.fullID }) {
                    Text("14 日間はすべて無料で使えます。試用が終わると読むことと聞くことは止まり（投げることとポケットはそのまま）、続けるには \(full.displayPrice) の買い切りです。")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button("購入を復元") {
                busy = true
                Task {
                    try? await AppStorePurchases.restore()
                    license.refresh()
                    busy = false
                }
            }
            .buttonStyle(.link)
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .task { products = (try? await AppStorePurchases.products()) ?? [] }
    }

    private func buy(_ id: String) {
        busy = true
        Task {
            do {
                if let date = try await AppStorePurchases.purchase(id) {
                    if id == AppStorePurchases.trialID { license.recordTrialStart(date) }
                    message = nil
                } else {
                    message = String(localized: "購入は完了しませんでした")
                }
            } catch {
                message = String(localized: "App Store に接続できませんでした")
            }
            license.refresh()
            busy = false
        }
    }
}
