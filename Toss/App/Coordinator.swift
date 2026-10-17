import AppKit
import OSLog
import SwiftUI
import TossCore

/// アプリの配線。ノッチのパネル、ポケット、スラム、ホットキー、住人の時計をここで結ぶ。
@MainActor
final class Coordinator {
    static let log = Logger(subsystem: "com.iam74k4.NotchPocket", category: "read")
    /// 実機での確かめ用（make device-log で読む）。docs/verify.md
    static let device = Logger(subsystem: "com.iam74k4.NotchPocket", category: "device")
    /// ショートカット（App Intents）から届くための入口。起動中の 1 つだけ
    static weak var current: Coordinator?
    let notchModel = NotchModel()
    let pocketModel: PocketModel
    private let store: PocketStore
    private var notchPanel: NotchPanel?
    private var pocketPanel: CardPanel?
    private var firstRunPanel: CardPanel?
    private var slam: SlamMonitor?
    private var hotKey: HotKey?
    private var copyHotKey: HotKey?
    private var geometry: NotchGeometry?
    private var residentTimer: Timer?
    private var mic: MicMonitor?
    private let stash = WindowStash()
    private let fan = FanPanel()
    private var fanTimer: Timer?
    private var restoreHotKey: HotKey?
    private var tossHotKey: HotKey?
    /// 最後に投げたクリップボードの changeCount。同じ物を二度投げない。
    private var tossedChangeCount = -1
    private var understander: any Understander = NoUnderstander()
    private let license = LicenseManager.shared

    init() {
        AppPaths.migrateDefaults()
        let dir = AppPaths.support
        if DemoPocket.isOn {
            // デモ: 一時フォルダの、封をしないポケット。本物のポケットと鍵束には触らない
            store = PocketStore(url: DemoPocket.storeURL(), cipher: PlainCipher())
        } else {
            // 封をして pocket.bin に保存する。鍵は Keychain。旧版の pocket.json があれば取り込んで消す。
            let cipher: any PocketCipher = KeychainCipher.load() ?? PlainCipher()
            store = PocketStore(url: dir.appendingPathComponent("pocket.bin"), cipher: cipher,
                                legacyURL: dir.appendingPathComponent("pocket.json"))
        }
        pocketModel = PocketModel.shared
    }

    func start() {
        Coordinator.current = self
        understander = FoundationModelsUnderstander.makeIfAvailable() ?? NoUnderstander()
        layout()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }
        registerMainHotKey()
        // 操作スペースが変わったら、メニューバーが隠れているか（フルスクリーンのアプリか）を見直す
        // 切り替えの直後はステータスバーの項目がまだ描かれていないことがあるので、少し置いて何度か見る
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                for ms in [350, 1500, 4000] { self?.checkMenuBar(delay: .milliseconds(ms)) }
            }
        }
        checkMenuBar(delay: .zero)
        NotificationCenter.default.addObserver(forName: .tossCalibrateSlam, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.startSlamCalibration() }
        }
        copyHotKey = HotKey(keyCode: HotKey.v, modifiers: HotKey.controlOption, id: 2) { [weak self] in self?.copyFirst() }
        restoreHotKey = HotKey(keyCode: HotKey.space, modifiers: HotKey.controlOptionShift, id: 3) { [weak self] in self?.stash.restoreLast() }
        tossHotKey = HotKey(keyCode: HotKey.t, modifiers: HotKey.controlOption, id: 4) { [weak self] in self?.tossClipboard() }
        stash.onChange = { [weak self] in self?.stashChanged() }
        notchModel.onRestoreTab = { [weak self] id in self?.stash.restore(id: id) }
        notchModel.onCloseTab = { [weak self] id in self?.stash.close(id: id) }
        notchModel.onRestoreAllTabs = { [weak self] in self?.stash.restoreAll() }
        pocketModel.onAction = { [weak self] item, destination in self?.run(destination, on: item) }
        // 写真 App や Mail のドラッグを受け取れなかったとき
        PromisedFiles.onFailure = { [weak self] in self?.pocketModel.toast = String(localized: "受け取れませんでした。もう一度投げてください") }
        pocketModel.onClose = { [weak self] in self?.closePocket() }
        pocketModel.onAsk = { [weak self] question in self?.ask(question) }
        pocketModel.onCancelAsk = { [weak self] in self?.cancelAsk() }
        pocketModel.onBlurField = { [weak self] in self?.pocketPanel?.makeFirstResponder(nil) }
        pocketModel.onUndo = { [weak self] in self?.undoRemove() }
        pocketModel.onBringBack = { [weak self] id in
            guard let self else { return }
            Task {
                let pocket = await store.bringBack(id: id)
                withAnimationIfVisible { self.show(pocket); self.select(id); self.pocketModel.toast = String(localized: "戻しました") }
                fitPocket(animated: true)
            }
        }
        pocketModel.onTranslated = { [weak self] id, text in
            guard let self else { return }
            Task {
                let pocket = await store.modify(id: id) { $0.translated = text }
                show(pocket)
                pocketModel.toast = String(localized: "翻訳しました")
            }
        }
        pocketModel.onHeightChange = { [weak self] _ in self?.fitPocket(animated: true) }
        Task { await reload() }
        if !AppSettings.firstRunShown {
            Task {
                try? await Task.sleep(for: .milliseconds(800))
                showFirstRun()
            }
        }
        residentTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickResident() }
        }
        let mic = MicMonitor()
        mic.onChange = { [weak self] live in self?.notchModel.micLive = live }
        mic.start()
        self.mic = mic
        NotificationCenter.default.addObserver(forName: AppSettings.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applySettings() }
        }
        applySettings()
        pocketModel.licenseNotice = license.notice
        license.onChange = { [weak self] in self?.licenseChanged() }
        pocketModel.intelligence = Intelligence.status
        // オンにした、準備が終わった、を拾う。読めるようになったら、読んでいない物を読む
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIntelligence() }
        }
        // 日付が変わると残り日数も変わる。1 時間ごとに見直す
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.license.refresh() }
        }
        // 翼の「やること」の数は時刻で変わる（期限を過ぎた支払い、古い物）。日付が変わったときと、1 分ごとに数え直す
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recountWings() }
        }
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.recountWings() }
        }
    }

    /// メニューバーが見えているか。ステータスバーの項目（layer 25）が画面にあれば見えている。フルスクリーンのスペースでは無い
    private func checkMenuBar(delay: Duration) {
        Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard let self else { return }
            let hidden = !Self.statusItemsOnScreen()
            if hidden != notchModel.menuBarHidden {
                notchModel.menuBarHidden = hidden
                Self.device.notice("check space menuBarHidden=\(hidden, privacy: .public)")
            }
        }
    }

    nonisolated static func statusItemsOnScreen() -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return true }
        let me = Int(getpid())
        return list.contains { w in
            (w[kCGWindowLayer as String] as? Int) == 25 && (w[kCGWindowOwnerPID as String] as? Int) != me
        }
    }

    private func checkIntelligence() {
        let status = Intelligence.status
        guard status != pocketModel.intelligence else { return }
        pocketModel.intelligence = status
        fitPocket(animated: true)
        guard status == .available else { return }
        understander = FoundationModelsUnderstander.makeIfAvailable() ?? NoUnderstander()
        pocketModel.toast = String(localized: "読めるようになりました")
        let unread = pocketModel.items.filter { $0.understanding == nil }.prefix(8)
        Task { for item in unread { await understand(item) } }
    }

    /// 鍵が入った、または試用が終わった。知らせを更新し、読めるようになったなら読んでいない物を読む。
    private func licenseChanged() {
        pocketModel.licenseNotice = license.notice
        fitPocket(animated: true)
        guard license.canRead else { return }
        let unread = pocketModel.items.filter { $0.understanding == nil }.prefix(5)
        Task { for item in unread { await understand(item) } }
    }

    private var registeredHotKey: (UInt32, UInt32)?

    private func registerMainHotKey() {
        let code = AppSettings.hotKeyCode, mods = AppSettings.hotKeyModifiers
        guard registeredHotKey == nil || registeredHotKey! != (code, mods) else { return }
        hotKey = nil
        hotKey = HotKey(keyCode: code, modifiers: mods) { [weak self] in self?.togglePocket() }
        registeredHotKey = (code, mods)
    }

    private var calibrationSamples: [Double] = []

    /// 「3 回叩いて決める」。上向きに横切った速さを 3 つ集め、中央値の 6 割を閾値にする。
    private func startSlamCalibration() {
        calibrationSamples = []
        slam?.onCalibrationSample = { [weak self] v in
            guard let self, v > 0.3 else { return }
            calibrationSamples.append(v)
            Feedback.slam()
            if calibrationSamples.count >= 3 {
                let sorted = calibrationSamples.sorted()
                let median = sorted[1]
                AppSettings.slamThreshold = min(2.0, max(0.45, (median * 0.6 * 100).rounded() / 100))
                slam?.onCalibrationSample = nil
                NotificationCenter.default.post(name: .tossSlamCalibrated, object: nil)
                applySettings()
            }
        }
    }

    /// 設定の変更をその場で反映する。
    private func applySettings() {
        registerMainHotKey()
        slam?.detector.threshold = AppSettings.slamThreshold
        slam?.enabled = AppSettings.slam.threshold != nil
        slam?.swipeEnabled = AppSettings.swipe
        notchModel.showGlyphs = AppSettings.glyphs
        if !AppSettings.resident { notchModel.residentVisible = false }
    }

    // MARK: 配置

    private func layout() {
        guard let screen = NotchGeometry.builtInScreen() else { return }
        let geometry = NotchGeometry(screen: screen)
        self.geometry = geometry
        notchModel.hardwareWidth = geometry.notchRect.width
        notchModel.hardwareHeight = geometry.notchRect.height
        notchModel.hasNotch = geometry.hasNotch

        let frame = geometry.panelFrame
        if let panel = notchPanel {
            panel.setFrame(frame, display: true)
        } else {
            let panel = NotchPanel(frame: frame)
            let drop = DropCatcherView(frame: NSRect(origin: .zero, size: frame.size))
            drop.hardwareHeight = geometry.notchRect.height
            drop.mouthRect = { [weak self, weak drop] in
                guard let self, let drop else { return .zero }
                // 黒い形（翼と角の丸みを含む）に、周りの遊びを 10pt
                let width = notchModel.hardwareWidth + (notchModel.hasItems ? notchModel.wingWidth * 2 : 0) + NotchView.fillet * 2 + 20
                let height = notchModel.hardwareHeight + 20
                let bounds = drop.bounds
                return CGRect(x: bounds.midX - width / 2, y: bounds.maxY - height, width: width, height: height)
            }
            drop.onEnter = { [weak self] in
                guard let self else { return }
                notchModel.hovering = true
                Feedback.hover()
                scheduleFan()
            }
            drop.onExit = { [weak self] in
                self?.notchModel.hovering = false
                self?.fanTimer?.invalidate()
            }
            drop.onDrop = { [weak self] dropped in
                self?.fanTimer?.invalidate()
                self?.fan.hide()
                self?.receive(dropped)
            }
            drop.onPress = { [weak self] down in self?.notchModel.pressed = down }
            drop.onClick = { [weak self] in self?.togglePocket() }
            drop.host(NotchView(model: notchModel))
            panel.contentView = drop
            panel.orderFrontRegardless()
            notchPanel = panel
        }

        let pocketFrame = NotchGeometry.pocketFrame(below: geometry.notchRect, width: PocketModel.width, height: pocketModel.contentHeight)
        if let pocket = pocketPanel {
            pocket.setFrame(pocketFrame, display: true)
        } else {
            let pocket = CardPanel(frame: pocketFrame)
            pocket.contentAnimates = true
            pocket.onVisibilityChange = { [weak self] shown in self?.pocketModel.visible = shown }
            pocket.host(PocketView(model: pocketModel))
            pocket.onClose = { [weak self] in self?.closePocket() }
            pocket.onKey = { [weak self] event in self?.pocketKey(event) ?? false }
            pocket.onFieldKey = { [weak self] event in
                // 欄の中では Esc だけ受ける。文か答えがあれば消し、無ければ欄から出る。
                // 日本語の変換中（下線の付いた文がある）は入力メソッドに渡す。変換の取り消しで質問ごと消さない
                guard let self, event.keyCode == 53 else { return false }
                if let editor = pocketPanel?.firstResponder as? NSTextView, editor.hasMarkedText() { return false }
                pocketModel.escapeField()
                return true
            }
            pocket.onEscape = { [weak self] in self?.pocketModel.escape() ?? false }
            pocketPanel = pocket
        }

        let target = SlamDetector.Target(minX: geometry.notchRect.minX, maxX: geometry.notchRect.maxX, bottomY: geometry.notchRect.minY)
        let mouth = geometry.notchRect.insetBy(dx: -(NotchGeometry.wideWingWidth + NotchView.fillet + 10), dy: -20)
        if let slam {
            slam.target = target
            slam.mouthRect = mouth
        } else {
            let monitor = SlamMonitor(target: target) { [weak self] velocity in
                guard let self else { return }
                Feedback.slam()
                if !(pocketPanel?.isShown ?? false) { Metrics.bump(.slamOpens); lastSlamOpen = ProcessInfo.processInfo.systemUptime }
                Self.device.notice("check slam velocity=\(velocity, privacy: .public)")
                if velocity > 3 * (AppSettings.slam.threshold ?? 1), notchModel.residentVisible {
                    notchModel.express(.dizzy, for: .milliseconds(1500))
                }
                togglePocket()
            }
            monitor.onMove = { [weak self] point in self?.cursorMoved(to: point) }
            monitor.onDragSession = { [weak self] on in
                self?.notchModel.dragging = on
                if !on { self?.fanTimer?.invalidate(); self?.fan.hide() }
            }
            monitor.mouthRect = mouth
            monitor.onWindowDragging = { [weak self] moving, over in
                guard let self else { return }
                // ウインドウを動かしているだけでは光らない。ノッチの口に入ったときだけ
                notchModel.dragging = moving && over
                if over != notchModel.hovering {
                    notchModel.hovering = over
                    if over { Feedback.hover() }
                }
            }
            monitor.onWindowThrow = { [weak self] id in self?.stashWindow(id) }
            monitor.onSwipe = { [weak self] down in
                Self.device.notice("check swipe \(down ? "down" : "up", privacy: .public)")
                guard let self, let pocketPanel else { return }
                if down, !pocketPanel.isShown { Feedback.open(); openPocket() }
                if !down, pocketPanel.isShown { closePocket() }
            }
            monitor.start()
            slam = monitor
        }
        slam?.enabled = AppSettings.slam.threshold != nil
    }

    // MARK: 投げながら選ぶ

    /// ノッチの上で 0.4 秒止まったら、ドラッグ中の物の種類に合う行き先を下に開く。
    private func scheduleFan() {
        fanTimer?.invalidate()
        fanTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.showFan() }
        }
    }

    private func showFan() {
        guard let geometry, !fan.isShown, let kind = DropCatcherView.kindOfDrag() else { return }
        let destinations: [Destination]
        switch kind {
        case .image: destinations = [Destinations.imageToJPEG, Destinations.imageResize, Destinations.airdrop, Destinations.copy]
        case .file: destinations = [Destinations.airdrop, Destinations.zip, Destinations.copy, Destinations.reveal]
        case .text, .url:
            // 文に日付があれば、読む前からリマインダーと予定を先に出す（DateResolver は決定的で速い）
            let text = NSPasteboard(name: .drag).string(forType: .string) ?? ""
            if kind == .text, DateResolver.resolve(in: text) != nil {
                destinations = [Destinations.reminder, Destinations.calendar, Destinations.copy, Destinations.translate]
            } else {
                destinations = [Destinations.copy, Destinations.translate, Destinations.pin]
            }
        }
        fan.show(destinations: destinations, below: geometry.notchRect) { [weak self] destination, dropped in
            guard let self else { return }
            fan.hide()
            receive(dropped, then: destination)
        }
    }

    // MARK: 受け取り

    /// toss://add?path=/… , toss://add?text=… , toss://pocket?toggle
    func handle(_ urls: [URL]) {
        for url in urls where ["toss", "notchpocket"].contains(url.scheme ?? "") {
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            switch url.host {
            case "add":
                var dropped: [DropCatcherView.Dropped] = []
                for q in query {
                    if q.name == "path", let v = q.value { dropped.append(.fileURL(URL(fileURLWithPath: v))) }
                    // 文が URL だけならリンク（ドラッグ、サービス、ショートカットと同じ扱い。共有メニューの選んだ文からも来る）
                    if q.name == "text", let v = q.value { dropped += DropCatcherView.parse(text: v) }
                    if q.name == "url", let v = q.value, let u = URL(string: v) { dropped.append(.url(u)) }
                }
                receive(dropped)
            case "pocket":
                togglePocket()
            case "halo":
                // 開発用: toss://halo?state=flash|thinking|mic|hover|drag|none で縁の光を見る
                let state = query.first(where: { $0.name == "state" })?.value ?? "none"
                notchModel.hovering = state == "hover"
                notchModel.dragging = state == "drag"
                notchModel.micLive = state == "mic"
                if state == "thinking", notchModel.thinking == 0 { notchModel.thinking = 1 } else if state != "thinking" { notchModel.thinking = 0 }
                if state == "flash" { notchModel.flashHalo() }
            case "undo":
                // 開発用: toss://undo で ⌘Z と同じ
                undoRemove()
            case "clip":
                // 開発用: toss://clip で ⌃⌥T と同じ
                tossClipboard()
            case "ask":
                // 開発用: toss://ask?q=…
                if let q = query.first(where: { $0.name == "q" })?.value { openPocket(); ask(q) }
            case "fan":
                // 開発用: toss://fan で固定の扇、toss://fan?text=… でその文をドラッグしている体で扇
                if let text = query.first(where: { $0.name == "text" })?.value {
                    let pb = NSPasteboard(name: .drag)
                    pb.clearContents()
                    pb.setString(text, forType: .string)
                    showFan()
                    Task { try? await Task.sleep(for: .seconds(4)); fan.hide() }
                } else if let geometry {
                    let ds = [Destinations.airdrop, Destinations.zip, Destinations.copy, Destinations.reveal]
                    fan.show(destinations: ds, below: geometry.notchRect) { _, _ in }
                    Task { try? await Task.sleep(for: .seconds(4)); fan.hide() }
                }
            case "stash":
                // 開発用: toss://stash?window=<CGWindowID>
                if let v = query.first(where: { $0.name == "window" })?.value, let id = UInt32(v) { stashWindow(CGWindowID(id)) }
            case "act":
                // 開発用: toss://act?dest=translate で先頭の項目に、&title=名前（元の名前か読んだ見出し）でその項目に行き先を実行する
                let title = query.first(where: { $0.name == "title" })?.value
                let target = title.map { t in pocketModel.items.first { $0.title == t || $0.understanding?.title == t } } ?? pocketModel.items.first
                if let id = query.first(where: { $0.name == "dest" })?.value, let d = Destinations.destination(id: id), let target {
                    run(d, on: target)
                }
            default:
                break
            }
        }
    }

    /// ⌃⌥T。コピーした物（文、ファイル、URL）をそのまま投げる。ドラッグできない場所からの口。
    func tossClipboard() {
        let pb = NSPasteboard.general
        if pb.changeCount == tossedChangeCount {
            pocketModel.toast = String(localized: "それはもう投げました")
            openPocket()
            return
        }
        let dropped = DropCatcherView.parse(pb)
        guard !dropped.isEmpty else {
            pocketModel.toast = String(localized: "コピーした物がありません。文かファイルをコピーしてから ⌃ ⌥ T")
            openPocket()
            return
        }
        tossedChangeCount = pb.changeCount
        receive(dropped)
    }

    /// サービスメニュー「Toss に投げる」や ⌃⌥T から。ドロップと同じ道を通る。
    /// 実体のファイルを使う行き先（ファイルが無いと失敗する。メールを文の物にしてはいけない）
    static let fileDestinations: Set<String> = [Destinations.copy.id, Destinations.airdrop.id, Destinations.imageToJPEG.id,
                                                Destinations.imageResize.id, Destinations.zip.id, Destinations.reveal.id, Destinations.open.id]

    /// .eml を読んでメールの物にする（画面の外で）。読めなければ nil
    nonisolated static func mailItem(at url: URL) async -> Item? {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let message = EmailMessage.parse(data) else { return nil }
            return Item.mail(message)
        }.value
    }

    /// 写真 App や Mail から受け取った写し（Received/<UUID>）を消す。メールは文の物にしたら写しは要らない
    nonisolated static func discardReceived(_ url: URL) {
        let folder = url.deletingLastPathComponent()
        guard folder.deletingLastPathComponent().standardizedFileURL.path == PromisedFiles.root.standardizedFileURL.path else { return }
        try? FileManager.default.removeItem(at: folder)
    }

    func receive(_ dropped: [DropCatcherView.Dropped], then destination: Destination? = nil) {
        var items: [Item] = []
        var mailFiles: [(index: Int, url: URL)] = []
        for d in dropped {
            switch d {
            case .text(let s):
                if let item = Item.text(s) { items.append(item) }
            case .url(let u):
                items.append(Item.url(u))
            case .fileURL(let u):
                let size = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int64) ?? nil
                var item = Item.file(path: u.path, byteCount: size)
                // 受け取った瞬間に覚える。サンドボックスでは、ここでしか許可を封じられない
                item.bookmark = FileAccess.bookmark(for: u)
                // Mail の一覧から引いたメール（.eml）は、読んでから文の物に置き換える（重いので画面の外で）。
                // 扇のファイルの行き先（AirDrop、zip、Finder…）に落としたときは、ファイルのまま
                if u.pathExtension.lowercased() == "eml", (size ?? 0) < 20_000_000,
                   !(destination.map { Self.fileDestinations.contains($0.id) } ?? false) {
                    mailFiles.append((items.count, u))
                }
                items.append(item)
            }
        }
        guard !items.isEmpty else { return }
        Metrics.bump(.throws_, by: items.count)
        notchModel.hovering = false
        notchModel.dragging = false
        slam?.endDragSession()
        notchModel.gulp()
        notchModel.flashHalo()
        Feedback.gulp()
        let firstThrow = !AppSettings.firstThrowDone
        if firstThrow {
            AppSettings.firstThrowDone = true
            AppSettings.firstRunShown = true
            firstRunPanel?.hide()
        }
        let received = items
        let mails = mailFiles
        Task {
            var items = received
            for (index, url) in mails {
                guard let mail = await Self.mailItem(at: url) else { continue }
                items[index] = mail
                Self.discardReceived(url)
            }
            var pocket = await store.snapshot()
            var toRead: [Item] = []
            var stored: [Item] = []   // 行き先はポケットに入っている物に（重複なら前からある物）
            var repeated = 0
            for item in items {
                let result = await store.receive(item)
                pocket = result.pocket
                stored.append(result.item)
                if !result.added { repeated += 1 }
                if result.needsReading { toRead.append(result.item) }
            }
            withAnimationIfVisible {
                self.show(pocket)
                if self.pocketPanel?.isShown == true, let last = stored.last { self.select(last.id) }
            }
            if repeated > 0 {
                pocketModel.toast = repeated == 1 ? String(localized: "もう入っていた物を上に戻しました") : String(localized: "もう入っていた \(repeated) 件を上に戻しました")
            }
            fitPocket(animated: true)
            if firstThrow {
                try? await Task.sleep(for: .milliseconds(650))
                pocketModel.toast = String(localized: "ここに入ります。ノッチをクリックすると開きます")
                openPocket()
            }
            if let destination {
                for item in stored { run(destination, on: item) }
            }
            // 一度にたくさん投げたら、モデルで読むのは先頭の 20 件まで。残りは規則だけで読む（何分も読み続けない）
            for (i, item) in toRead.enumerated() {
                if i < 20 { await understand(item) } else { await understandPlainly(item) }
            }
        }
    }

    /// 規則だけで読む（モデルを使わない）。大量に投げたときの残り。
    private func understandPlainly(_ item: Item) async {
        guard license.reserveRead() else { return }
        var updated = FileAccess.prepare(item) ?? item
        if updated.extractedText == nil, let text = await ContentExtractor.extract(updated) { updated.extractedText = text }
        let reading = FoundationModelsUnderstander.plainReading(updated, body: updated.text ?? updated.extractedText ?? "")
        license.finishRead(succeeded: true)
        Self.log.notice("read plain kind=\(item.kind.rawValue, privacy: .public)")
        let found = updated
        let pocket = await store.modify(id: item.id) { current in
            Self.copyLocation(from: found, to: &current)
            if current.extractedText == nil { current.extractedText = found.extractedText }
            current.understanding = reading
        }
        show(pocket, bump: true)
    }

    // MARK: 聞く

    /// ショートカットから聞かれたとき。答えの文を返し、ポケットにも残す。
    func answer(_ question: String) async -> String {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return String(localized: "質問が空です") }
        guard Asker.isAvailable else { return String(localized: "この Mac では考えません。でも投げることはできます") }
        guard license.canRead else { return license.blockedMessage }
        Metrics.bump(.asks)
        notchModel.thinking += 1
        defer { notchModel.thinking -= 1 }
        let text = (try? await Asker.ask(q, items: pocketModel.items) { _ in }) ?? String(localized: "読もうとしましたが、むずかしい。人間に任せます。")
        // ポケットを開いたとき、何を聞いた答えか分かるように欄にも残す
        cancelAsk()
        pocketModel.question = q
        pocketModel.answer = .init(question: q, text: text, done: true)
        return text
    }

    /// ショートカットから開くとき。開いていれば何もしない。
    func showPocket() {
        guard let pocketPanel, !pocketPanel.isShown else { return }
        Feedback.open()
        openPocket()
    }

    private func ask(_ question: String) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        guard Asker.isAvailable else {
            pocketModel.toast = String(localized: "この Mac では考えません。でも投げることはできます")
            return
        }
        guard license.canRead else {
            pocketModel.toast = license.blockedMessage
            return
        }
        Metrics.bump(.asks)
        // 質問は欄に残す（ショートカットや開発用の口から聞いたときも、何を聞いたか見える）
        pocketModel.question = q
        pocketModel.answer = .init(question: q, text: "", done: false)
        // 前の問いがまだ書いていれば止める。古い答えが新しい問いの下に出ないように、回ごとに番号を振る
        cancelAsk()
        askGeneration += 1
        let generation = askGeneration
        notchModel.thinking += 1
        let items = pocketModel.items
        askTask = Task {
            defer { notchModel.thinking -= 1 }
            let text: String
            do {
                // Coordinator はアプリと同じだけ生きる。Task がもう self を持っているので、ここも同じく持つ
                text = try await Asker.ask(q, items: items) { partial in
                    guard self.askGeneration == generation else { return }
                    self.pocketModel.answer = .init(question: q, text: partial, done: false)
                }
            } catch {
                text = String(localized: "読もうとしましたが、むずかしい。人間に任せます。")
            }
            guard askGeneration == generation, !Task.isCancelled else { return }
            pocketModel.answer = .init(question: q, text: text, done: true)
            fitPocket(animated: true)
        }
    }

    private var askTask: Task<Void, Never>?
    private var askGeneration = 0

    /// 書いている途中の答えを止める。続きの文字も、終わりの答えも、もう画面に書かない
    private func cancelAsk() {
        askGeneration += 1
        askTask?.cancel()
        askTask = nil
    }

    // MARK: ウインドウを仕舞う

    private func stashWindow(_ id: CGWindowID) {
        notchModel.hovering = false
        notchModel.dragging = false
        guard WindowStash.isTrusted else {
            Self.device.notice("check stash needs accessibility")
            WindowStash.promptForTrust()
            pocketModel.toast = String(localized: "ウインドウを仕舞うには、アクセシビリティで NotchPocket をオンにしてください")
            openPocket()
            return
        }
        do {
            let entry = try stash.stash(windowNumber: id)
            Self.device.notice("check stash ok app=\(entry.appName, privacy: .public)")
            if let geometry {
                WindowGhost.play(from: entry.frame, into: NSPoint(x: geometry.notchRect.midX, y: geometry.notchRect.midY))
            }
            notchModel.gulp()
            notchModel.flashHalo()
            Feedback.gulp()
        } catch {
            pocketModel.toast = String(localized: "このウインドウは仕舞えませんでした")
        }
    }

    private func stashChanged() {
        notchModel.tabs = stash.entries.map { NotchModel.Tab(id: $0.id, icon: $0.icon, name: $0.appName) }
    }

    /// 欄の外でのキー。↑↓ で選ぶ、Enter で主ボタン、⌫ で消す、⌘Z で取り消す、Tab で聞く欄、⌘, で設定、Esc で答えを消すか閉じる。
    /// 文字のキーは欄に回さない（日本語入力の取りこぼしを避ける）。⌘ の付いたほかのキーはそのまま通す。
    private func pocketKey(_ event: NSEvent) -> Bool {
        let command = event.modifierFlags.contains(.command)
        // 押しっぱなしの繰り返しは ↑↓ だけ。⌫ や Enter を押し続けて、何件も消したり実行したりしない
        if event.isARepeat, event.keyCode != 125, event.keyCode != 126 { return event.type == .keyDown && !command }
        // 全キーボード操作でボタンにフォーカスがあるときは、Tab と Space をそのボタンに渡す
        if pocketPanel?.controlHasFocus == true, event.keyCode == 48 || event.keyCode == 49 { return false }
        switch event.keyCode {
        case 126: pocketModel.moveSelection(-1)                    // ↑
        case 125: pocketModel.moveSelection(1)                     // ↓
        case 36, 76: pocketModel.activateSelection()               // Enter
        case 51, 117: pocketModel.removeSelection()                // ⌫ / Delete / ⌘⌫
        case 6 where command: undoRemove()                         // ⌘Z
        case 43 where command: pocketModel.settingsRequest = true  // ⌘,
        case 48: pocketModel.askFocused = true                     // Tab
        case 53: if !pocketModel.escape() { closePocket() }        // Esc
        default:
            // ⌘ のほかのキーはそのまま通す。文字のキーは欄に回さず飲む（全キーボード操作でボタンにフォーカスがあれば通す）
            return !command && !event.modifierFlags.contains(.control) && pocketPanel?.controlHasFocus != true
        }
        return true
    }

    /// 終了するときは、仕舞ったウインドウを全部戻す。
    func restoreAllWindows() {
        stash.restoreAll()
    }

    // MARK: 初回の 30 秒

    private func showFirstRun() {
        guard let geometry else { return }
        let frame = NotchGeometry.pocketFrame(below: geometry.notchRect, width: FirstRunView.size.width, height: FirstRunView.size.height)
        let panel = CardPanel(frame: frame)
        panel.host(FirstRunView { [weak self] in self?.closeFirstRun() })
        panel.onClose = { }   // 外をクリックしても消さない。投げるか、閉じるまで出ている
        firstRunPanel = panel
        panel.show()
    }

    private func closeFirstRun() {
        AppSettings.firstRunShown = true
        firstRunPanel?.hide()
    }

    private func understand(_ item: Item) async {
        guard license.reserveRead() else { return }
        notchModel.thinking += 1
        pocketModel.thinkingIDs.insert(item.id)
        defer { notchModel.thinking -= 1; pocketModel.thinkingIDs.remove(item.id) }
        var updated = FileAccess.prepare(item) ?? item
        if updated.path != item.path || updated.bookmark != item.bookmark {
            let found = updated
            _ = await store.modify(id: item.id) { Self.copyLocation(from: found, to: &$0) }
        }
        // まず中身の文字を取り出す（PDF、文書、画像の OCR）。取り出せたら保存して「文字をコピー」が出る
        if updated.extractedText == nil, let text = await ContentExtractor.extract(updated) {
            updated.extractedText = text
            let found = updated
            let pocket = await store.modify(id: item.id) { current in
                Self.copyLocation(from: found, to: &current)
                current.extractedText = text
            }
            show(pocket)
        }
        // 背景のアプリはモデルの利用が絞られることがあるので、失敗したら 2 秒置いて 2 回まで試す
        var result: Understanding?
        for attempt in 0..<3 {
            if let r = try? await understander.understand(updated) { result = r; break }
            if attempt < 2 { try? await Task.sleep(for: .seconds(2)) }
        }
        Self.log.notice("read kind=\(item.kind.rawValue, privacy: .public) ok=\(result != nil, privacy: .public) extracted=\(updated.extractedText != nil, privacy: .public)")
        license.finishRead(succeeded: result != nil)
        guard let result else { return }
        // 読んでいる間にピン留めや翻訳が入っていても消さないよう、読みだけを今の物に当てる
        let pocket = await store.modify(id: item.id) { $0.understanding = result }
        show(pocket, bump: true)
        fitPocket(animated: true)
        if notchModel.residentVisible { notchModel.express(.happy, for: .milliseconds(1100)) }
    }

    private func reload() async {
        if DemoPocket.isOn, DemoPocket.seeds, await store.snapshot().isEmpty {
            let english = !(Bundle.main.preferredLocalizations.first ?? "ja").hasPrefix("ja")
            for item in DemoPocket.items(english: english).reversed() { _ = await store.add(item) }
        }
        if await store.isReadOnly {
            // 消える知らせにしない。保存されないまま投げ続けて、終了で失うことになる
            pocketModel.storeNotice = String(localized: "ポケットの保存を読めませんでした。上書きしないよう、この起動では保存しません")
        } else if await store.setAside != nil {
            pocketModel.toast = String(localized: "前のポケットを開けませんでした。消さずに残してあり、次に開けたら戻します")
        } else if case let n = await store.restoredCount, n > 0 {
            pocketModel.toast = String(localized: "前のポケットから \(n) 件戻しました")
        }
        let pocket = await store.purge()
        show(pocket, bump: false)
        fitPocket(animated: false)
        Self.sweepReceived(keeping: (pocket.recent + pocket.past).compactMap(\.path))
    }

    /// 写真 App や Mail から受け取った写しのうち、ポケットのどの物も指していない物を消す（消した物、30 日で消えた物の写し）。起動のたび
    nonisolated static func sweepReceived(keeping paths: [String], in folder: URL? = nil) {
        let root = (folder ?? PromisedFiles.root).standardizedFileURL
        guard let folders = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        let kept = Set(paths.map { URL(fileURLWithPath: $0).deletingLastPathComponent().standardizedFileURL.path })
        for folder in folders where !kept.contains(folder.standardizedFileURL.path) {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// その行を選んで、見える所までスクロールする
    private func select(_ id: UUID) {
        pocketModel.selectedID = id
        pocketModel.scrollTarget = id
    }

    /// ポケットが開いていれば、行が消える・戻るのを動かして見せる
    private func withAnimationIfVisible(_ body: () -> Void) {
        if pocketPanel?.isShown == true { withAnimation(.easeOut(duration: 0.25), body) } else { body() }
    }

    /// ポケットの中身を画面に。翼の数も合わせる。数字を弾ませるのは、読み終えたとき（bump: true）だけ
    private func show(_ pocket: Pocket, bump: Bool = false) {
        pocketModel.clock = Date()
        pocketModel.apply(pocket)
        updateWings(pocket, bump: bump)
    }

    /// 前に数えた「やること」の数。増えたら数字を弾ませ、0 になったら白く一閃
    private var lastTodoCount: Int?

    /// 翼に出すのは「やること」の数 1 つだけ。読み終えて増えたときだけ弾む（起動時の読み込みや取り消しでは弾まない）。
    /// 片付けや消すで 0 になったら白く一閃。
    private func updateWings(_ pocket: Pocket, bump: Bool) {
        let recent = pocket.recent
        let actions = NextActions.list(recent)
        let todo = actions.count
        notchModel.itemCount = recent.count
        notchModel.todoCount = todo
        notchModel.overdue = actions.contains { $0.isOverdue() }
        notchModel.showGlyphs = AppSettings.glyphs
        if let last = lastTodoCount {
            if bump, todo > last { notchModel.bumpCount() }
            if last > 0, todo == 0 { notchModel.flashHalo() }
        }
        lastTodoCount = todo
    }

    /// 日付が進むと「やること」から外れる物がある（払い終えた日、14 日より前）。数え直すだけで、弾みも一閃もしない
    private func recountWings() {
        pocketModel.clock = Date()
        let actions = pocketModel.actions
        notchModel.todoCount = actions.count
        notchModel.overdue = actions.contains { $0.isOverdue() }
        lastTodoCount = actions.count
    }

    // MARK: ポケット

    /// メニューバーのメニューから。ポケットを開いて、その行を選ぶ
    func showPocket(selecting id: UUID) {
        if pocketPanel?.isShown != true { Feedback.open(); openPocket() }
        select(id)
    }

    func togglePocket() {
        guard let pocketPanel else { return }
        if pocketPanel.isShown { closePocket() } else { Feedback.open(); openPocket() }
    }

    private func openPocket() {
        guard let pocketPanel, geometry != nil else { return }
        firstRunPanel?.hide()
        notchModel.residentVisible = false
        recountWings()
        pocketModel.prepareForOpen()
        pocketModel.askFocused = false
        fitPocket(animated: false)
        pocketPanel.show()
        slam?.pocketRect = pocketPanel.frame
        // 開いた直後は聞く欄にフォーカスを置かない（↑↓ Enter ⌫ を行に使う）
        DispatchQueue.main.async { pocketPanel.makeFirstResponder(nil) }
    }

    /// ポケットの高さを、SwiftUI が測った中身の高さに合わせる。開いている間に増えたら、上を固定したまま下に伸びる。
    private func fitPocket(animated: Bool) {
        guard let pocketPanel, let geometry else { return }
        let height = min(PocketModel.maxHeight, max(80, pocketModel.contentHeight))
        let frame = NotchGeometry.pocketFrame(below: geometry.notchRect, width: PocketModel.width, height: height)
        if animated && pocketPanel.isShown {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.25
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                pocketPanel.animator().setFrame(frame, display: true)
            }
        } else {
            pocketPanel.setFrame(frame, display: false)
        }
        slam?.pocketRect = frame
    }

    private func closePocket() {
        if lastSlamOpen > 0, ProcessInfo.processInfo.systemUptime - lastSlamOpen < 2 { Metrics.bump(.slamQuickClose) }
        lastSlamOpen = 0
        pocketPanel?.hide()
    }

    private func copyFirst() {
        guard let first = pocketModel.items.first else { return }
        run(Destinations.copy, on: first)
    }

    private var lastSlamOpen: TimeInterval = 0

    // MARK: 取り消し

    /// 直前の、取り消せる操作。消した物か、片付けた「やること」
    private enum Undoable { case removed(Item), done(UUID) }
    private var lastUndoable: Undoable?
    private var undoExpiry: Task<Void, Never>?

    /// 消した物を 10 秒だけ覚えておく。その間は「元に戻す」と ⌘Z で戻せる。
    private func rememberRemoved(_ item: Item) {
        remember(.removed(item), title: item.understanding?.title ?? item.title)
    }

    /// 片付けた「やること」も 10 秒だけ戻せる
    private func rememberDone(_ item: Item) {
        remember(.done(item.id), title: item.understanding?.title ?? item.title)
    }

    private func remember(_ undoable: Undoable, title: String) {
        lastUndoable = undoable
        undoExpiry?.cancel()
        undoExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.lastUndoable = nil
        }
    }

    func undoRemove() {
        guard let undoable = lastUndoable else { return }
        lastUndoable = nil
        undoExpiry?.cancel()
        if case .done(let id) = undoable {
            Task {
                let pocket = await store.modify(id: id) { $0.doneAt = nil }
                // 選択と知らせは並びの更新と同じ回で入れる（後から入れると、移った行が選んだ見た目にならず、知らせが描かれないことがある）
                withAnimationIfVisible { self.show(pocket); self.select(id); self.pocketModel.toast = String(localized: "戻しました") }
            }
            return
        }
        guard case .removed(let item) = undoable else { return }
        Task {
            // 消したあとで同じ物を投げ直していたら、二重に戻さない
            if await store.snapshot().duplicate(of: item) != nil {
                pocketModel.toast = String(localized: "もう入っています")
                return
            }
            let pocket = await store.restore(item)
            withAnimationIfVisible { self.show(pocket); self.select(item.id); self.pocketModel.toast = String(localized: "戻しました") }
            fitPocket(animated: true)
            Self.log.notice("undo restored items=\(pocket.count, privacy: .public)")
            // 読んでいる途中で消した物は、読みが無いまま戻るので読み直す
            if item.understanding == nil { await understand(item) }
        }
    }

    private func run(_ destination: Destination, on item: Item) {
        // 「行き先を押した」は、投げた物を使ったときだけ数える（消す、ピン留めは数えない）
        if destination.id != Destinations.remove.id, destination.id != Destinations.pin.id { Metrics.bump(.presses) }
        lastSlamOpen = 0
        if destination.id == Destinations.translate.id {
            if let translated = item.translated {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(translated, forType: .string)
                pocketModel.toast = String(localized: "訳をコピーしました")
            } else {
                pocketModel.toast = String(localized: "翻訳しています…")
                pocketModel.translationRequest = item
            }
            Task { _ = await store.pressed(destination: destination.id) }
            return
        }
        // ファイルは使う直前に今の場所を確かめる（動かしても追える。サンドボックスでは許可を開く）
        var item = item
        var moved = false
        // 実体を使う行き先だけ。済み、返事、リマインダー、予定、文字をコピー、消す、ピン留めは、ファイルが無くても動く
        if item.kind == .file || item.kind == .image, Self.fileDestinations.contains(destination.id) {
            guard let ready = FileAccess.prepare(item) else {
                pocketModel.toast = String(localized: "ファイルが見つかりません。動かしたか消した物は、もう一度投げてください")
                return
            }
            moved = ready != item
            item = ready
        }
        Task {
            if moved {
                let found = item
                _ = await store.modify(id: item.id) { Self.copyLocation(from: found, to: &$0) }
            }
            let outcome = await DestinationRunner.run(destination, on: item)
            var pocket = await store.pressed(destination: destination.id)
            var message = outcome.message
            var undoable = false
            switch outcome {
            case .removed:
                FileAccess.release(item.id)
                pocket = await store.remove(id: item.id)
                rememberRemoved(item)
                undoable = true
                Self.log.notice("removed items=\(pocket.count, privacy: .public)")
            case .produced(let newItem, _):
                pocket = await store.add(newItem)
            case .updated(let changed, _):
                // 行き先が変えるのはピン留めだけ。今の物に当てる
                pocket = await store.modify(id: changed.id) { $0.pinned = changed.pinned }
            case .done:
                // 「やること」の主ボタンか「済み」なら、その物は片付いた
                if let action = NextActions.action(for: item), destination.id == action.primary.id || destination.id == Destinations.markDone.id {
                    pocket = await store.modify(id: item.id) { $0.doneAt = Date() }
                    rememberDone(item)
                    undoable = true
                    Feedback.open()
                    if destination.id != Destinations.markDone.id {
                        message = String(localized: "\(outcome.message) · 済みにしました")
                    }
                }
            case .unavailable:
                break
            }
            let wasAction = pocketModel.actions.contains { $0.id == item.id }
            let nowDone = pocket.recent.first(where: { $0.id == item.id })?.doneAt != nil
            // 行の動きと知らせは同じ回で画面に出す（別の回にすると、キーで押したときに知らせが描かれないことがあった）
            withAnimationIfVisible {
                self.show(pocket)
                // 片付けたら、残ったやることの先頭を選ぶ。やることが無くなったら片付けた行のまま
                if wasAction, nowDone, let next = self.pocketModel.actions.first { self.select(next.id) }
                self.pocketModel.toast = message
                if undoable { self.pocketModel.offerUndo() }
            }
            fitPocket(animated: true)
            Self.device.notice("check action \(destination.id, privacy: .public) \(String(describing: outcome).prefix(9), privacy: .public)")
            // 送る系（コピー、AirDrop、Finder、リマインダー、予定、文字をコピー）は、やることが済んだので少し見せて閉じる
            let closing: Set<String> = ["copy", "airdrop", "reveal", "open", "reminder", "calendar", "copyText", "replyMail"]
            if case .done = outcome, closing.contains(destination.id) {
                try? await Task.sleep(for: .milliseconds(700))
                if pocketModel.toast == message { closePocket() }
            }
        }
    }

    // MARK: 住人

    private func tickResident() {
        guard AppSettings.resident, !(pocketPanel?.isShown ?? false) else {
            notchModel.residentVisible = false
            return
        }
        // 画面がロックされている間は出さない（誰も見ていないのに描き続けない）
        if Self.screenLocked() {
            notchModel.residentVisible = false
            blinkTimer?.invalidate()
            blinkTimer = nil
            return
        }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .mouseMoved)
        let hour = Calendar.current.component(.hour, from: Date())
        notchModel.night = hour >= 22 || hour < 6
        notchModel.full = pocketModel.items.count > 12
        let showResident = idle >= AppSettings.residentIdleSeconds
        if showResident != notchModel.residentVisible { Self.device.notice("check resident \(showResident ? "shown" : "hidden", privacy: .public) idle=\(Int(idle), privacy: .public)") }
        notchModel.residentVisible = showResident
        if notchModel.residentVisible, blinkTimer == nil {
            blinkTimer = Timer.scheduledTimer(withTimeInterval: 4.6, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.blinkOnce() }
            }
        } else if !notchModel.residentVisible {
            blinkTimer?.invalidate()
            blinkTimer = nil
        }
    }

    private var blinkTimer: Timer?

    /// ファイルの今の場所（動いた、名前が変わった）を写す
    nonisolated static func copyLocation(from found: Item, to current: inout Item) {
        current.path = found.path
        current.bookmark = found.bookmark
        if current.title != found.title, found.kind == .file || found.kind == .image { current.title = found.title }
    }

    static func screenLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (session?["CGSSessionScreenIsLocked"] as? Bool) == true || (session?["CGSSessionScreenIsLocked"] as? Int) == 1
    }

    private func blinkOnce() {
        guard notchModel.residentVisible else { return }
        notchModel.blink = true
        Task {
            try? await Task.sleep(for: .milliseconds(110))
            notchModel.blink = false
        }
    }

    private func cursorMoved(to point: NSPoint) {
        guard notchModel.residentVisible, let geometry else { return }
        let center = NSPoint(x: geometry.notchRect.midX, y: geometry.notchRect.minY)
        let dx = point.x - center.x, dy = point.y - center.y
        let d = min(1, hypot(dx, dy) / 400)
        let a = atan2(-dy, dx) // SwiftUI は y が下向き
        notchModel.pupil = CGPoint(x: cos(a) * d * 3, y: sin(a) * d * 2.2)
    }
}
