import AppIntents
import Foundation
import OSLog
import UniformTypeIdentifiers

/// ショートカット、Spotlight、Siri から Toss を使う口。ノッチへ投げるのと同じ道を通る。
/// 製品の中では「AI」と言わない。名前は動詞（投げる、聞く、開く）。

enum TossIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notRunning
    case empty

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notRunning: return "Toss がまだ起動していません"
        case .empty: return "投げる物がありません"
        }
    }
}

struct TossTextIntent: AppIntent {
    static var title: LocalizedStringResource { "Toss に投げる" }
    static var description: IntentDescription { IntentDescription("文や URL をポケットに入れます。Mac の中で読み、次にやることを並べます。") }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "文", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        Logger(subsystem: "com.iam74k4.Toss", category: "device").notice("check intent \(String(describing: Self.self), privacy: .public)")
        guard let coordinator = Coordinator.current else { throw TossIntentError.notRunning }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TossIntentError.empty }
        coordinator.receive(DropCatcherView.parse(text: trimmed))
        return .result(dialog: "ポケットに入れました")
    }
}

struct TossFileIntent: AppIntent {
    static var title: LocalizedStringResource { "ファイルを Toss に投げる" }
    static var description: IntentDescription { IntentDescription("ファイルや画像をポケットに入れます。PDF と文書は中身を、画像は文字を読みます。") }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "ファイル", supportedContentTypes: [.item])
    var files: [IntentFile]

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        Logger(subsystem: "com.iam74k4.Toss", category: "device").notice("check intent \(String(describing: Self.self), privacy: .public)")
        guard let coordinator = Coordinator.current else { throw TossIntentError.notRunning }
        var dropped: [DropCatcherView.Dropped] = []
        var opened: [URL] = []
        for file in files {
            if let url = file.fileURL {
                if url.startAccessingSecurityScopedResource() { opened.append(url) }
                dropped.append(.fileURL(url))
            } else if let url = try? Self.keep(file) {
                // 場所のないファイル（ほかのアクションが作った物）は、Toss の受け取り箱に置く
                dropped.append(.fileURL(url))
            }
        }
        guard !dropped.isEmpty else { throw TossIntentError.empty }
        // 受け取る瞬間にブックマークを作るので、許可はその間だけ開けばよい
        coordinator.receive(dropped)
        opened.forEach { $0.stopAccessingSecurityScopedResource() }
        return .result(dialog: dropped.count == 1 ? IntentDialog("ポケットに入れました") : IntentDialog("\(dropped.count) 件をポケットに入れました"))
    }

    @MainActor
    static func keep(_ file: IntentFile) throws -> URL {
        let inbox = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Toss/Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let name = file.filename.isEmpty ? String(localized: "受け取り") : file.filename
        let url = FileAccess.unique(inbox.appendingPathComponent(name))
        try file.data.write(to: url)
        return url
    }
}

struct AskPocketIntent: AppIntent {
    static var title: LocalizedStringResource { "ポケットに聞く" }
    static var description: IntentDescription { IntentDescription("投げた物について聞きます。答えは Mac の中で作り、3 文以内で返します。") }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "質問")
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        Logger(subsystem: "com.iam74k4.Toss", category: "device").notice("check intent \(String(describing: Self.self), privacy: .public)")
        guard let coordinator = Coordinator.current else { throw TossIntentError.notRunning }
        let answer = await coordinator.answer(question)
        return .result(value: answer, dialog: IntentDialog(stringLiteral: answer))
    }
}

struct OpenPocketIntent: AppIntent {
    static var title: LocalizedStringResource { "ポケットを開く" }
    static var description: IntentDescription { IntentDescription("ノッチの下にポケットを開きます。") }
    static var openAppWhenRun: Bool { false }

    @MainActor
    func perform() async throws -> some IntentResult {
        Logger(subsystem: "com.iam74k4.Toss", category: "device").notice("check intent \(String(describing: Self.self), privacy: .public)")
        guard let coordinator = Coordinator.current else { throw TossIntentError.notRunning }
        coordinator.showPocket()
        return .result()
    }
}

/// 何も設定しなくても、ショートカットと Spotlight に出る。
struct TossShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TossTextIntent(), phrases: ["\(.applicationName) に投げる", "\(.applicationName) に入れる"],
                    shortTitle: "Toss に投げる", systemImageName: "tray.and.arrow.down")
        AppShortcut(intent: AskPocketIntent(), phrases: ["\(.applicationName) に聞く", "\(.applicationName) のポケットに聞く"],
                    shortTitle: "ポケットに聞く", systemImageName: "sparkle")
        AppShortcut(intent: OpenPocketIntent(), phrases: ["\(.applicationName) のポケットを開く"],
                    shortTitle: "ポケットを開く", systemImageName: "tray")
    }
}
